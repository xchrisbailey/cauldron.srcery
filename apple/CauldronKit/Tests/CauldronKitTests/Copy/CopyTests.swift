import CauldronKit
import Testing

/// Every string and its tone, by dotted path, read off the catalogue by reflection. A
/// section holds only `CopyString`s and nested groups; anything else is reported as a stray.
private struct Walk {
  var strings: [String: CopyString] = [:]
  var strays: [String] = []
}

private func walk(_ value: Any, path: String, into result: inout Walk) {
  for child in Mirror(reflecting: value).children {
    guard let label = child.label else { continue }
    let childPath = path.isEmpty ? label : "\(path).\(label)"
    if let string = child.value as? CopyString {
      result.strings[childPath] = string
    } else if Mirror(reflecting: child.value).displayStyle == .struct {
      walk(child.value, path: childPath, into: &result)
    } else {
      result.strays.append(childPath)
    }
  }
}

private let catalogue: Walk = {
  var result = Walk()
  walk(Copy.catalogue, path: "", into: &result)
  return result
}()

/// Sections that exist only in the native app, so the TypeScript reference has no copy of them.
private let nativeOnlyPrefixes = [
  "settings.", "export.", "recipeEditor.", "brewMode.", "macMenu.", "importNative.",
  "libraryNative.", "reminders.",
]

private func isNativeOnly(_ path: String) -> Bool {
  nativeOnlyPrefixes.contains { path.hasPrefix($0) }
}

@Suite("Copy module")
struct CopyTests {
  @Test func everyEntryIsAMarkedCopyString() {
    #expect(catalogue.strays.isEmpty, "not CopyStrings: \(catalogue.strays)")
    #expect(catalogue.strings.count > 200)
    for (path, string) in catalogue.strings {
      #expect(!string.text.isEmpty, "\(path) is empty")
    }
  }

  @Test func holdsExactlyTheReferenceStringsWithoutArguments() {
    let expected = Set(CopyReference.strings.map(\.path))
    let actual = Set(catalogue.strings.keys.filter { !isNativeOnly($0) })
    #expect(actual.subtracting(expected).sorted() == [], "extra strings")
    #expect(expected.subtracting(actual).sorted() == [], "missing strings")
  }

  @Test("keeps each string's text and its voice or plain marking", arguments: CopyReference.strings)
  func matchesTheReference(_ reference: CopyReferenceString) {
    guard let string = catalogue.strings[reference.path] else {
      Issue.record("\(reference.path) is missing")
      return
    }
    #expect(string.text == reference.text, "\(reference.path)")
    #expect(string.magic == reference.magic, "\(reference.path)")
    #expect(string.tone == reference.tone, "\(reference.path)")
  }

  @Test("builds each string that takes arguments", arguments: CopyReference.calls)
  func matchesTheReferenceWithArguments(_ reference: CopyReferenceCall) {
    #expect(reference.actual.text == reference.text, "\(reference.call)")
    #expect(reference.actual.magic == reference.magic, "\(reference.call)")
    #expect(reference.actual.tone == reference.tone, "\(reference.call)")
  }

  @Test func settingsIsNativeOnlyAndPlain() {
    let settings = catalogue.strings.filter { $0.key.hasPrefix("settings.") }
    #expect(settings.count > 8)
    #expect(settings.values.allSatisfy { $0.tone == .plain })
  }

  @Test func remindersIsNativeOnlyAndPlain() {
    let reminders = catalogue.strings.filter { $0.key.hasPrefix("reminders.") }
    #expect(reminders.count == 24)
    #expect(reminders.values.allSatisfy { $0.tone == .plain })

    #expect(Copy.reminders.sheet.setupTitle == .plain("Allow access to Reminders"))
    #expect(
      Copy.reminders.sheet.setupBody
        == .plain(
          "Cauldron needs access to your Reminders lists so you can pick one and add ingredients. Nothing is added until you confirm."
        )
    )
    #expect(Copy.reminders.sheet.setupButton == .plain("Allow access to Reminders"))
    #expect(
      Copy.reminders.sheet.chooseListPrompt == .plain("Choose a Reminders list for this device.")
    )

    let sheetMissing = Copy.reminders.sheet.missingList("Groceries")
    #expect(
      sheetMissing == .plain("Groceries isn't available anymore. Pick another list to continue."))

    let missing = Copy.reminders.settings.missingList("Groceries")
    #expect(missing.tone == .plain)
    #expect(missing.text == "Groceries isn't available in Reminders anymore. Choose another list.")

    let addedOne = Copy.reminders.recipe.added(1, to: "Groceries")
    #expect(addedOne == .plain("Added 1 item to Groceries."))
    let addedMany = Copy.reminders.recipe.added(4, to: "Groceries")
    #expect(addedMany == .plain("Added 4 items to Groceries."))

    let selected = Copy.reminders.sheet.selectedCount(3, total: 5)
    #expect(selected == .plain("3 of 5 selected"))

    let addOne = Copy.reminders.sheet.addItems(1, to: "Groceries")
    #expect(addOne == .plain("Add 1 item to Groceries"))
    let addMany = Copy.reminders.sheet.addItems(3, to: "Groceries")
    #expect(addMany == .plain("Add 3 items to Groceries"))

    let saveFailed = Copy.reminders.sheet.saveFailed("Groceries")
    #expect(saveFailed == .plain("Couldn't add items to Groceries. Try again."))
  }

  @Test func closeMatchCopyIsNativeOnlyAndPlain() {
    #expect(catalogue.strings["libraryNative.closeMatches"] == .plain("Close matches"))
    #expect(Copy.libraryNative.matched("chicken") == .plain("Matched chicken"))
    #expect(
      Copy.libraryNative.anotherName("aubergine", for: "eggplant")
        == .plain("aubergine, another name for eggplant"))
    #expect(
      Copy.libraryNative.matchedMissing("spicy, peanut", missing: "noodles")
        == .plain("Matched spicy, peanut · no noodles"))
  }

  @Test func stillReadingCopyIsNativeOnlyAndPlain() {
    #expect(
      Copy.libraryNative.stillReading(140)
        == .plain("Still reading 140 recipes for search. Results may grow."))
    #expect(
      Copy.libraryNative.stillReading(1)
        == .plain("Still reading 1 recipe for search. Results may grow."))
    #expect(isNativeOnly("libraryNative.stillReading"))
  }

  @Test func leavesOutTheAuthAndAccountStrings() {
    #expect(catalogue.strings.keys.allSatisfy { !$0.hasPrefix("auth.") })
    for path in [
      "errors.unauthorized", "pageTitles.signIn", "pageTitles.signUp",
      "pageTitles.forgotPassword", "pageTitles.resetPassword", "pageTitles.account",
    ] {
      #expect(catalogue.strings[path] == nil, "\(path) has no native screen")
    }
  }

  @Test func theRemovedScreensLeaveNoCopyBehind() {
    for prefix in ["week.", "gather.", "tracker.", "describeNative."] {
      #expect(catalogue.strings.keys.allSatisfy { !$0.hasPrefix(prefix) }, "\(prefix)")
    }
    for path in ["nav.week", "nav.gather", "nav.tracker", "library.openWeek"] {
      #expect(catalogue.strings[path] == nil, "\(path) left with its screen")
    }
  }
}

/// Plurals and optional arguments, spelled out as literals rather than derived.
@Suite("Copy with arguments")
struct CopyArgumentTests {
  @Test func displayFormattersPreserveVisibleSpacingAndPunctuation() {
    #expect(Copy.display.calories("250", unit: "kcal").text == "250 kcal")
    #expect(Copy.display.compactUnit("12", unit: "g").text == "12g")
    #expect(Copy.display.alternative("2", unit: "oz").text == "(2 oz)")
    #expect(Copy.display.parenthesized("optional").text == "(optional)")
    #expect(Copy.display.labeledValue("Total", "250 kcal").text == "Total: 250 kcal")
    #expect(Copy.display.withLabelAndDetail("Check this", detail: nil).text == "Check this")
    #expect(
      Copy.display.withLabelAndDetail("Check this", detail: "misread").text
        == "Check this: misread")
    #expect(Copy.display.commaSeparated("flour", "sifted").text == "flour, sifted")
    #expect(Copy.display.commaSeparated("flour", nil).text == "flour")
    #expect(Copy.display.joined(["one", "two"], separator: " ").text == "one two")
    #expect(
      Copy.display.macroTotal(
        calories: "250", caloriesUnit: "kcal", protein: "12", proteinUnit: "protein",
        carbs: "30", carbsUnit: "carbs", fat: "8", fatUnit: "fat", grams: "g"
      ).text == "250 kcal · 12g protein · 30g carbs · 8g fat"
    )
    #expect(
      Copy.display.withSuffix("Added to the box.", suffix: "Check the yield.").text
        == "Added to the box. Check the yield.")
    #expect(
      Copy.display.accessibleStepAndTimer("1 of 3", text: "Stir the sauce", timer: nil).text
        == "1 of 3. Stir the sauce")
    #expect(
      Copy.display.accessibleStepAndTimer("1 of 3", text: "Stir the sauce", timer: "2:00").text
        == "1 of 3. Stir the sauce 2:00")
  }

  @Test func pluralsFollowTheCount() {
    #expect(Copy.library.count(1).text == "1 recipe")
    #expect(Copy.library.count(0).text == "0 recipes")
    #expect(Copy.library.count(12).text == "12 recipes")
  }

  @Test func deleteConfirmationsKeepTheVerbVoiceAndTheLiteralPlain() {
    let banish = Copy.recipes.banishConfirm("Dal")
    #expect(banish.verb == CopyString.voice("Delete", magic: "Banish"))
    #expect(banish.confirm == CopyString.plain("Delete Dal? You can undo it straight after."))
    #expect(banish.confirm.magic == nil)
  }
}

/// The enum-keyed lookups views use instead of switching on a case themselves.
@Suite("Copy lookups by enum")
struct CopyLookupTests {
  @Test func everyImportFailureHasAPlainMessage() {
    for code in ImportFailureCode.allCases {
      #expect(Copy.imports.failure(code).tone == .plain, "\(code)")
    }
    #expect(
      Copy.imports.failure(.timeout).text
        == "That took too long. Try again, or paste the recipe text instead.")
  }

  @Test func wholeAndFractionalLimitsPrintLikeTheWebApp() {
    #expect(Copy.validation.numberBetween(0, 2000).text == "Use a number from 0 to 2000.")
    #expect(Copy.validation.numberBetween(0.2, 0.4).text == "Use a number from 0.2 to 0.4.")
  }
}

/// The brand rule: magic verbs with plain nouns. Errors, quantities, step controls and the
/// literal part of delete confirmations are always plain.
@Suite("Copy tone rules")
struct CopyToneTests {
  private func tones(under prefix: String) -> [String: Tone] {
    catalogue.strings.filter { $0.key.hasPrefix(prefix) }.mapValues(\.tone)
  }

  @Test func errorsValidationAndQuantitiesAreAlwaysPlain() {
    for prefix in ["errors.", "validation.", "quantities."] {
      let found = tones(under: prefix)
      #expect(!found.isEmpty, "\(prefix) has strings")
      #expect(found.values.allSatisfy { $0 == .plain }, "\(prefix) must be plain")
    }
  }

  @Test func failureMessagesArePlainEverywhere() {
    for (path, string) in catalogue.strings where path.contains(".couldnt") {
      #expect(string.tone == .plain, "\(path)")
    }
    for (path, string) in catalogue.strings where path.hasPrefix("imports.") {
      let failures = [
        "couldntRead", "noRecipe", "noRecipeInText", "spokenOnly", "tooLarge", "blocked", "timeout",
        "unavailable", "dailyLimit", "couldntStart",
      ]
      if failures.contains(where: { path == "imports.\($0)" }) {
        #expect(string.tone == .plain, "\(path)")
      }
    }
  }

  @Test func brewingControlsArePlainAndOnlyBrewedIsVoice() {
    let voiced = tones(under: "brewing.").filter { $0.value == .voice }.keys
    #expect(Array(voiced) == ["brewing.brewed"])
  }

  @Test func theVoiceStringsAreTheMagicVerbs() {
    let voiced = catalogue.strings.filter { $0.value.tone == .voice }.values.compactMap(\.magic)
    #expect(voiced.contains("Conjure a recipe"))
    #expect(voiced.contains("Distill"))
    #expect(voiced.contains("Start brewing"))
    #expect(voiced.contains("Brewed"))
    #expect(voiced.count > 10)
  }
}

/// The Magic words switch: every voice string has an everyday form, used by default, and a
/// magic one. No everyday string says a magic word.
@Suite("Copy wording")
struct CopyWordingTests {
  private static let magicWords = [
    "conjure", "distill", "summon", "brew", "banish", "simmer", "divin",
  ]

  /// The Magic words note and the proper app-icon names intentionally name these words in both
  /// wordings.
  private static let namesTheMagicWords: Set<String> = [
    "settings.wording.magicWordsNote",
    "settings.appIcon.porcelainBrew",
    "settings.appIcon.openSimmer",
  ]

  /// Every string of the catalogue, plus the strings built by functions: the reference calls
  /// and every provider's AI and key-help strings.
  private static var everyString: [String: CopyString] {
    var all = catalogue.strings
    for call in CopyReference.calls { all[call.call] = call.actual }
    let settings = Copy.settings.ai
    for provider in AIProvider.allCases {
      let name = provider.rawValue
      all["ai.keyHelpTitle(\(name))"] = settings.keyHelpTitle(provider)
      for (index, step) in settings.keySteps(provider).enumerated() {
        all["ai.keySteps(\(name))[\(index)]"] = step
      }
      all["ai.openKeyPage(\(name))"] = settings.openKeyPage(provider)
      all["ai.keyLabel(\(name))"] = settings.keyLabel(provider)
      all["ai.hint(\(name))"] = settings.hint(provider)
      all["ai.ready(\(name))"] = settings.ready(provider)
      all["ai.missingKey(\(name))"] = settings.missingKey(provider)
      all["ai.invalidKey(\(name))"] = settings.invalidKey(provider)
      all["ai.noCredit(\(name))"] = settings.noCredit(provider)
      all["ai.rateLimited(\(name))"] = settings.rateLimited(provider)
      all["ai.invalidModel(\(name))"] = settings.invalidModel(provider)
    }
    for code in ImportFailureCode.allCases {
      all["imports.failure(\(code))"] = Copy.imports.failure(code)
    }
    for count in [1, 12] {
      all["ai.estimateMissing(\(count))"] = settings.estimateMissing(count)
      all["ai.waiting(\(count))"] = settings.waiting(count)
    }
    all["importNative.estimatedMacros"] = Copy.importNative.estimatedMacros("420 kcal")
    all["reminders.settings.missingList"] = Copy.reminders.settings.missingList("Groceries")
    all["reminders.recipe.added(1)"] = Copy.reminders.recipe.added(1, to: "Groceries")
    all["reminders.recipe.added(4)"] = Copy.reminders.recipe.added(4, to: "Groceries")
    all["reminders.sheet.selectedCount"] = Copy.reminders.sheet.selectedCount(2, total: 5)
    all["reminders.sheet.addItems(1)"] = Copy.reminders.sheet.addItems(1, to: "Groceries")
    all["reminders.sheet.addItems(4)"] = Copy.reminders.sheet.addItems(4, to: "Groceries")
    all["reminders.sheet.missingList"] = Copy.reminders.sheet.missingList("Groceries")
    all["reminders.sheet.saveFailed"] = Copy.reminders.sheet.saveFailed("Groceries")
    return all
  }

  private static func containsAMagicWord(_ text: String) -> Bool {
    let lowered = text.lowercased()
    return magicWords.contains { lowered.contains($0) }
  }

  @Test func everyVoiceStringHasADifferentMagicForm() {
    var voiced = 0
    for (path, string) in Self.everyString where string.magic != nil {
      voiced += 1
      #expect(string.tone == .voice, "\(path) has a magic form, so it is voice")
      #expect(!string.text.isEmpty, "\(path) has no everyday form")
      #expect(string.magic?.isEmpty == false, "\(path) has an empty magic form")
      #expect(string.text != string.magic, "\(path) reads the same in both wordings")
    }
    #expect(voiced > 15)
    for (path, string) in Self.everyString where string.tone == .voice {
      #expect(string.magic != nil, "\(path) is voice but has no magic form")
    }
    for (path, string) in Self.everyString where string.tone == .plain {
      #expect(string.magic == nil, "\(path) is plain but has a magic form")
    }
  }

  @Test func noEverydayStringSaysAMagicWord() {
    #expect(Self.everyString.count > 300)
    for (path, string) in Self.everyString where !Self.namesTheMagicWords.contains(path) {
      #expect(!Self.containsAMagicWord(string.text), "\(path): \(string.text)")
    }
  }

  @Test func theMagicFormsAreTheOnesThatSayMagicWords() {
    let magic = Self.everyString.values.compactMap(\.magic)
    #expect(magic.contains { $0.contains("Conjure") })
    #expect(magic.contains { $0.contains("Distill") })
    #expect(magic.contains { $0.contains("Brew") })
    #expect(magic.contains { $0.contains("Banish") })
    #expect(magic.contains { $0.contains("Simmering") })
    #expect(magic.contains { $0.contains("Divine") })
  }

  /// Decision 40: estimating a recipe's macros reads "Estimate" by default and "Divine" with
  /// Magic words on. Its errors read the same in both.
  @Test func estimatingMacrosHasBothWordingsAndItsErrorsStayEveryday() {
    #expect(Copy.editor.divineMacros == .voice("Estimate macros", magic: "Divine macros"))
    #expect(Copy.editor.divining == .voice("Estimating…", magic: "Divining…"))
    #expect(
      Copy.settings.ai.estimateMissing(1)
        == .voice("Estimate macros for 1 recipe", magic: "Divine macros for 1 recipe"))
    #expect(
      Copy.settings.ai.estimateMissing(3)
        == .voice("Estimate macros for 3 recipes", magic: "Divine macros for 3 recipes"))
    for error in [
      Copy.editor.divineFailed, Copy.editor.divineNeedsIngredients, Copy.editor.divineUnavailable,
      Copy.recipeEditor.divineQueued,
    ] {
      #expect(error.tone == .plain)
      #expect(error.text(.magic) == error.text(.everyday))
    }
    #expect(Copy.settings.ai.waiting(1) == .plain("1 estimate is waiting."))
    #expect(Copy.settings.ai.waiting(2) == .plain("2 estimates are waiting."))
    #expect(Copy.importNative.estimatedMacros("420 kcal") == .plain("420 kcal · estimate"))
  }

  @Test func textReadsTheWordingTheCookChose() {
    for (path, string) in Self.everyString {
      #expect(string.text(.everyday) == string.text, "\(path)")
      #expect(string.text(.magic) == (string.magic ?? string.text), "\(path)")
    }
    #expect(Copy.recipes.conjure.text(.everyday) == "New recipe")
    #expect(Copy.recipes.conjure.text(.magic) == "Conjure a recipe")
    #expect(Copy.recipes.saving.text(.magic) == "Simmering…")
    #expect(Copy.recipeView.banished("Dal").text(.magic) == "Banished Dal.")
    #expect(Copy.recipeView.banished("Dal").text(.everyday) == "Deleted Dal.")
  }

  @Test func aPlainStringReadsTheSameInBothWordings() {
    let plainString = Copy.errors.notFound
    #expect(plainString.text(.magic) == plainString.text(.everyday))
  }

  @Test func theSettingsSwitchAndAppearanceChoices() {
    #expect(Wording.allCases == [.everyday, .magic])
    #expect(Copy.settings.wording.magicWords == .plain("Magic words"))
    #expect(
      Copy.settings.wording.magicWordsNote
        == .plain(
          "Swap everyday words for spellbook ones: Conjure, Distill, Summon, Brew, Divine, Banish.")
    )
    #expect(Copy.settings.appearance.light.text == "Light")
    #expect(Copy.settings.appearance.dark.text == "Dark")
    #expect(Copy.settings.appearance.system.text == "Follow system")
  }
}
