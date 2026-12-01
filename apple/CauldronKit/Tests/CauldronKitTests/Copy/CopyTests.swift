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
  "libraryNative.",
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
    #expect(string.tone == reference.tone, "\(reference.path)")
  }

  @Test("builds each string that takes arguments", arguments: CopyReference.calls)
  func matchesTheReferenceWithArguments(_ reference: CopyReferenceCall) {
    #expect(reference.actual.text == reference.text, "\(reference.call)")
    #expect(reference.actual.tone == reference.tone, "\(reference.call)")
  }

  @Test func settingsIsNativeOnlyAndPlain() {
    let settings = catalogue.strings.filter { $0.key.hasPrefix("settings.") }
    #expect(settings.count > 8)
    #expect(settings.values.allSatisfy { $0.tone == .plain })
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
    #expect(banish.verb == CopyString.voice("Banish"))
    #expect(banish.confirm == CopyString.plain("Banish Dal? You can undo it straight after."))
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
    let voiced = catalogue.strings.filter { $0.value.tone == .voice }.values.map(\.text)
    #expect(voiced.contains("Conjure a recipe"))
    #expect(voiced.contains("Distill"))
    #expect(voiced.contains("Start brewing"))
    #expect(voiced.contains("Brewed"))
    #expect(voiced.count > 10)
  }
}
