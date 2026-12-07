import CauldronKit
import Foundation
import SwiftData
import Testing

@testable import Cauldron

@MainActor
@Suite("SwiftData model")
struct DataModelTests {
  private func context() throws -> ModelContext {
    ModelContext(try CauldronStore.container(.inMemory))
  }

  // MARK: CloudKit rules

  @Test func everyAttributeIsOptionalOrDefaulted() {
    for entity in CauldronStore.schema.entities {
      for attribute in entity.attributes {
        #expect(
          attribute.isOptional || attribute.defaultValue != nil,
          "\(entity.name).\(attribute.name) needs a default or to be optional")
      }
    }
  }

  @Test func nothingIsUnique() {
    for entity in CauldronStore.schema.entities {
      #expect(entity.uniquenessConstraints.isEmpty, "\(entity.name) has a uniqueness constraint")
      for attribute in entity.attributes {
        #expect(!attribute.isUnique, "\(entity.name).\(attribute.name) is unique")
      }
    }
  }

  @Test func everyRelationshipIsOptionalWithAnInverse() {
    for entity in CauldronStore.schema.entities {
      for relationship in entity.relationships {
        #expect(relationship.isOptional, "\(entity.name).\(relationship.name) must be optional")
        #expect(
          relationship.inverseName != nil, "\(entity.name).\(relationship.name) needs an inverse")
        #expect(
          relationship.deleteRule != .deny, "\(entity.name).\(relationship.name) can't use deny")
      }
    }
  }

  @Test func photosAreStoredOutsideTheDatabase() throws {
    let photo = try #require(CauldronStore.schema.entities.first { $0.name == "PhotoRecord" })
    let image = try #require(photo.attributes.first { $0.name == "imageData" })
    #expect(image.options.contains(.externalStorage))
  }

  @Test func theSchemaHoldsEveryModel() {
    #expect(CauldronStore.schema.entities.count == CauldronStore.models.count)
  }

  // MARK: Recipes

  @Test func aRecipeKeepsItsIngredientsStructured() throws {
    let context = try context()
    let recipe = RecipeRecord(title: "Shakshuka with feta")
    let parsed = parseIngredientLine("1 1/2 cups (190g) flour, sifted")
    let ingredient = Ingredient(
      section: "For the base", quantity: parsed.quantity, unit: parsed.unit, item: parsed.item,
      note: parsed.note, optional: parsed.optional, alt: parsed.alt, original: parsed.original,
      itemKey: ingredientKey(parsed.item))
    recipe.ingredients = [ingredient]
    recipe.steps = [Step(section: nil, text: "Simmer for 10 minutes.", timerSeconds: 600)]
    recipe.macros = Macros(calories: 310, protein: 17, carbs: 18, fat: 19)
    recipe.macrosSource = .page
    recipe.lastCookedOn = LocalDate("2026-10-11")
    context.insert(recipe)
    try context.save()

    let saved = try #require(try context.fetch(FetchDescriptor<RecipeRecord>()).first)
    #expect(saved.ingredients == [ingredient])
    #expect(saved.ingredients.first?.quantity == Quantity(min: 1.5, max: nil))
    #expect(saved.ingredients.first?.unit == .cup)
    #expect(saved.ingredients.first?.original == "1 1/2 cups (190g) flour, sifted")
    #expect(saved.steps.first?.timerSeconds == 600)
    #expect(saved.macros == Macros(calories: 310, protein: 17, carbs: 18, fat: 19))
    #expect(saved.macrosSource == .page)
    #expect(saved.lastCookedOn == LocalDate("2026-10-11"))
    #expect(saved.sourcePlatform == .manual)
    #expect(!saved.isBanished)
  }

  @Test func aNewRecipeHasNoIngredientsOrSteps() {
    let recipe = RecipeRecord(title: "Empty")
    #expect(recipe.ingredients.isEmpty)
    #expect(recipe.steps.isEmpty)
    #expect(recipe.macros == .none)
  }

  @Test func deletingARecipeTakesItsPhotoAndCooksButKeepsItsTags() throws {
    let context = try context()
    let day = try #require(LocalDate("2026-10-11"))
    let recipe = RecipeRecord(title: "Overnight oats")
    let photo = PhotoRecord(imageData: Data([1, 2, 3]), width: 4, height: 3)
    let cook = CookRecord(cookedOn: day)
    let tag = TagRecord(name: "Breakfast", kind: .meal)
    for model in [recipe, photo, cook, tag] as [any PersistentModel] {
      context.insert(model)
    }
    recipe.photo = photo
    recipe.cooks = [cook]
    recipe.tags = [tag]
    try context.save()

    context.delete(recipe)
    try context.save()

    #expect(try context.fetchCount(FetchDescriptor<PhotoRecord>()) == 0)
    #expect(try context.fetchCount(FetchDescriptor<CookRecord>()) == 0)
    #expect(try context.fetchCount(FetchDescriptor<TagRecord>()) == 1)
  }

  /// The retired models stay in the schema so the store keeps opening and syncing as before,
  /// and nothing builds one any more but the store itself.
  @Test func theRetiredModelsStayRegisteredAndCanBeBuilt() throws {
    let context = try context()
    let names = Set(CauldronStore.schema.entities.map(\.name))
    for name in [
      "PlanEntryRecord", "PlannedBatchRecord", "GatherItemRecord", "GatherSourceRecord",
      "PantryItemRecord", "DiaryEntryRecord", "FavouriteRecord", "WeighInRecord",
      "HealthDismissalRecord", "BodyProfileRecord", "TargetsRecord", "AIJobRecord",
    ] {
      #expect(names.contains(name), "\(name) must stay in the schema")
    }
    let recipe = RecipeRecord(title: "Soup")
    let entry = PlanEntryRecord()
    context.insert(recipe)
    context.insert(entry)
    entry.recipe = recipe
    try context.save()
    #expect(recipe.planEntries?.count == 1)
    context.delete(recipe)
    try context.save()
    #expect(entry.recipe == nil)
  }

  /// The queue's record came back into use (decision 40) exactly as 0.4.x kept it registered:
  /// the same fields, types, defaults and relationships, so the schema doesn't change and no
  /// CloudKit deploy is needed.
  @Test func theJobRecordKeepsItsSchemaFieldForField() throws {
    let entity = try #require(CauldronStore.schema.entities.first { $0.name == "AIJobRecord" })
    let attributes = Dictionary(
      uniqueKeysWithValues: entity.attributes.map {
        ($0.name, "\($0.valueType)|\($0.isOptional)")
      })
    #expect(
      attributes == [
        "id": "UUID|false", "kindRaw": "String|false", "statusRaw": "String|false",
        "input": "Optional<String>|true", "attempts": "Int|false",
        "lastError": "Optional<String>|true", "createdAt": "Date|false",
        "updatedAt": "Date|false",
      ])
    let relationships = Dictionary(
      uniqueKeysWithValues: entity.relationships.map { ($0.name, $0.destination) })
    #expect(relationships == ["recipe": "RecipeRecord", "diaryEntry": "DiaryEntryRecord"])
    let recipeJobs = try #require(
      CauldronStore.schema.entities.first { $0.name == "RecipeRecord" }?.relationships
        .first { $0.name == "aiJobs" })
    #expect(recipeJobs.destination == "AIJobRecord" && recipeJobs.deleteRule == .cascade)
    let entryJobs = try #require(
      CauldronStore.schema.entities.first { $0.name == "DiaryEntryRecord" }?.relationships
        .first { $0.name == "aiJobs" })
    #expect(entryJobs.destination == "AIJobRecord" && entryJobs.deleteRule == .cascade)

    let job = AIJobRecord()
    #expect(job.kindRaw == "recipeMacros" && job.statusRaw == "waiting" && job.attempts == 0)
    #expect(job.input == nil && job.lastError == nil)
  }

  /// A meal estimate the retired Tracker left reads back as one, and a kind from a newer build
  /// reads as none, so neither is ever taken for a recipe's job.
  @Test func everyStoredJobKindReadsAsItself() throws {
    let context = try context()
    for raw in ["recipeMacros", "mealEstimate", "somethingNewer"] {
      let job = AIJobRecord()
      job.kindRaw = raw
      job.input = raw
      context.insert(job)
    }
    try context.save()
    let kinds = Dictionary(
      uniqueKeysWithValues: try context.fetch(FetchDescriptor<AIJobRecord>()).map {
        ($0.input ?? "", $0.kind)
      })
    #expect(kinds["recipeMacros"] == .recipeMacros)
    #expect(kinds["mealEstimate"] == .mealEstimate)
    #expect(kinds["somethingNewer"] == .some(nil))
  }

  @Test func theStoreHasItsOwnFolderAndNeverTheSharedDefault() throws {
    let url = try CauldronStore.storeURL()
    #expect(url.lastPathComponent == "Cauldron.store")
    #expect(url.deletingLastPathComponent().lastPathComponent == "computer.srcery.cauldron")
    #expect(url.lastPathComponent != "default.store")
  }

  @Test func aDebugLocalStoreIsAFileOfItsOwn() throws {
    let synced = try CauldronStore.storeURL(.synced)
    let local = try CauldronStore.storeURL(.local)
    #expect(local.lastPathComponent == "Cauldron-local.store")
    #expect(local.deletingLastPathComponent() == synced.deletingLastPathComponent())
  }

  @Test func theAppOpensTheSyncedStoreUnlessToldOtherwise() {
    #expect(CauldronStore.launchMode(environment: [:], arguments: ["Cauldron"]) == .synced)
    #expect(
      CauldronStore.launchMode(
        environment: [CauldronStore.uiTestInMemoryEnvironmentKey: "1"], arguments: ["Cauldron"])
        == .inMemory)
    #expect(
      CauldronStore.launchMode(
        environment: [CauldronStore.uiTestInMemoryEnvironmentKey: "1"], arguments: ["Cauldron"],
        debugBuild: false) == .unavailable)
    #expect(
      CauldronStore.launchMode(
        environment: [
          CauldronStore.uiTestInMemoryEnvironmentKey: "1",
          "XCTestConfigurationFilePath": "/x",
        ], arguments: ["Cauldron"], debugBuild: false) == .unavailable)
    #expect(throws: LaunchError.uiTestStoreUnavailableOutsideDebug) {
      try CauldronStore.container(.unavailable)
    }
    #expect(
      CauldronStore.launchMode(
        environment: ["XCTestConfigurationFilePath": "/x"], arguments: ["Cauldron", "-localStore"])
        == .inMemory)
    #if DEBUG
      #expect(
        CauldronStore.launchMode(
          environment: [CauldronStore.uiTestInMemoryEnvironmentKey: "1"],
          arguments: ["Cauldron", "-localStore"]
        ) == .inMemory)
      #expect(
        CauldronStore.launchMode(
          environment: [CauldronStore.uiTestInMemoryEnvironmentKey: "true"], arguments: ["Cauldron"]
        )
          == .synced)
      #expect(
        CauldronStore.launchMode(environment: [:], arguments: ["Cauldron", "-localStore"])
          == .local)
    #endif
  }

  @Test func theHostAppStaysInMemoryUnderTest() {
    guard case .inMemory = CauldronStore.launchMode else {
      Issue.record("a test run must not open the on-disk store")
      return
    }
  }

  @Test func eachInMemoryContainerIsSeparate() throws {
    let first = try context()
    let second = try context()
    first.insert(RecipeRecord(title: "Only here"))
    try first.save()
    #expect(try second.fetchCount(FetchDescriptor<RecipeRecord>()) == 0)
  }

  // MARK: Duplicates from two devices

  @Test func theMostRecentPreferencesWin() throws {
    let context = try context()
    let older = PreferencesRecord()
    older.unitSystem = .metric
    older.updatedAt = Date(timeIntervalSince1970: 100)
    let newer = PreferencesRecord()
    newer.unitSystem = .us
    newer.updatedAt = Date(timeIntervalSince1970: 200)
    context.insert(older)
    context.insert(newer)

    #expect(try context.current(PreferencesRecord.self)?.unitSystem == .us)
    let later = Date.now.addingTimeInterval(Deduplication.grace + 60)
    #expect(try Deduplication.tidy(context, now: later) == 1)
    try context.save()
    let left = try context.fetch(FetchDescriptor<PreferencesRecord>())
    #expect(left.map(\.unitSystem) == [.us])
  }

  @Test func aTieIsBrokenTheSameWayEverywhere() throws {
    let context = try context()
    let stamp = Date(timeIntervalSince1970: 100)
    let rows = (0..<4).map { _ in PreferencesRecord() }
    for row in rows {
      row.updatedAt = stamp
      context.insert(row)
    }
    let expected = rows.map(\.id.uuidString).min()
    #expect(Deduplication.keeper(of: rows)?.id.uuidString == expected)
    #expect(Deduplication.keeper(of: rows.reversed())?.id.uuidString == expected)
  }

  @Test func duplicateTagsMergeTheirRecipes() throws {
    let context = try context()
    let soup = RecipeRecord(title: "Soup")
    let oats = RecipeRecord(title: "Oats")
    let first = TagRecord(name: "Vegan", kind: .diet)
    first.updatedAt = Date(timeIntervalSince1970: 100)
    let second = TagRecord(name: "vegan", kind: .diet)
    second.updatedAt = Date(timeIntervalSince1970: 200)
    for model in [soup, oats, first, second] as [any PersistentModel] { context.insert(model) }
    soup.tags = [first]
    oats.tags = [second]
    try context.save()

    #expect(try Deduplication.tidy(context) == 1)
    try context.save()
    let tags = try context.fetch(FetchDescriptor<TagRecord>())
    #expect(tags.map(\.name) == ["vegan"])
    #expect(Set((tags.first?.recipes ?? []).map(\.title)) == ["Soup", "Oats"])
  }

  @Test func cooksAreDeduplicatedByRecipeAndDay() throws {
    let context = try context()
    let day = try #require(LocalDate("2026-10-11"))
    let recipe = RecipeRecord(title: "Soup")
    let other = RecipeRecord(title: "Oats")
    context.insert(recipe)
    context.insert(other)
    for _ in 0..<2 {
      let cook = CookRecord(cookedOn: day)
      context.insert(cook)
      cook.recipe = recipe
    }
    let otherCook = CookRecord(cookedOn: day)
    context.insert(otherCook)
    otherCook.recipe = other
    try context.save()

    // Made a moment ago, so they are left for now.
    #expect(try Deduplication.tidy(context) == 0)
    let later = Date.now.addingTimeInterval(Deduplication.grace + 60)
    #expect(try Deduplication.tidy(context, now: later) == 1)
    try context.save()
    #expect(try context.fetchCount(FetchDescriptor<CookRecord>()) == 2)
    #expect(try Deduplication.tidy(context, now: later) == 0)
  }

  /// A delete syncs and beats a later edit of the same row, so a duplicate another device
  /// may still be editing is not deleted. Reads ignore it in the meantime.
  @Test func aRecentDuplicateIsLeftInPlace() throws {
    let context = try context()
    let now = Date(timeIntervalSince1970: 1_000_000)
    let phone = PreferencesRecord()
    phone.unitSystem = .metric
    phone.updatedAt = now.addingTimeInterval(-200)
    let mac = PreferencesRecord()
    mac.unitSystem = .us
    mac.updatedAt = now.addingTimeInterval(-100)
    context.insert(phone)
    context.insert(mac)
    try context.save()

    #expect(try Deduplication.tidy(context, now: now) == 0)
    #expect(try context.current(PreferencesRecord.self)?.unitSystem == .us)

    // The phone's cook corrects their own row before the Mac's arrives: it now wins.
    phone.unitSystem = .asWritten
    phone.updatedAt = now
    #expect(try context.current(PreferencesRecord.self)?.unitSystem == .asWritten)

    let later = now.addingTimeInterval(Deduplication.grace + 1)
    #expect(try Deduplication.tidy(context, now: later) == 1)
    try context.save()
    let left = try context.fetch(FetchDescriptor<PreferencesRecord>())
    #expect(left.map(\.unitSystem) == [.asWritten])
  }

  // MARK: Change stamps

  @Test func savingAChangeStampsTheRow() throws {
    let context = try context()
    let stamp = Date(timeIntervalSince1970: 5_000)
    let stamps = ChangeStamps(on: context) { stamp }
    let preferences = PreferencesRecord()
    preferences.updatedAt = Date(timeIntervalSince1970: 100)
    let untouched = RecipeRecord(title: "Soup")
    untouched.updatedAt = Date(timeIntervalSince1970: 100)
    context.insert(preferences)
    context.insert(untouched)
    try context.save()
    #expect(preferences.updatedAt == Date(timeIntervalSince1970: 100))

    preferences.unitSystem = .metric
    try context.save()
    #expect(preferences.updatedAt == stamp)
    #expect(untouched.updatedAt == Date(timeIntervalSince1970: 100))

    let fresh = ModelContext(context.container)
    #expect(try fresh.current(PreferencesRecord.self)?.updatedAt == stamp)
    withExtendedLifetime(stamps) {}
  }

  // MARK: Stored lists

  @Test func aListThatCannotBeEncodedLeavesTheStoredOneAlone() {
    let recipe = RecipeRecord(title: "Soup")
    recipe.ingredients = parseLines(["1 onion", "2 cups stock"])
    var broken = recipe.ingredients
    broken[0].quantity = Quantity(min: .infinity, max: nil)
    recipe.ingredients = broken
    #expect(recipe.ingredients.map(\.item) == ["onion", "stock"])
    #expect(recipe.ingredients.first?.quantity?.min == 1)
  }

  /// A newer build can write a line this one can't read. It costs only that line, and the
  /// recipe says it must not be rewritten from here.
  @Test func anUnreadableLineIsSkippedAndFlagged() throws {
    let recipe = RecipeRecord(title: "Soup")
    recipe.ingredients = parseLines(["1 onion", "2 cups stock"])
    #expect(recipe.canRewriteIngredients)

    var lines = try #require(
      JSONSerialization.jsonObject(with: recipe.ingredientsData) as? [[String: Any]])
    lines[1]["unit"] = "unit-from-the-future"
    recipe.ingredientsData = try JSONSerialization.data(withJSONObject: lines)

    #expect(recipe.ingredients.map(\.item) == ["onion"])
    #expect(!recipe.canRewriteIngredients)
  }

  @Test func searchTextCoversTitleIngredientsAndTags() throws {
    let context = try context()
    let recipe = RecipeRecord(title: "Tomato Soup")
    context.insert(recipe)
    recipe.ingredients = parseLines(["1 Onion"])
    let tag = TagRecord(name: "Weeknight", kind: .other)
    context.insert(tag)
    recipe.tags = [tag]
    recipe.refreshSearchText()
    #expect(recipe.searchText == "tomato soup onion weeknight")
  }

  private func parseLines(_ lines: [String]) -> [Ingredient] {
    readIngredientBlock(lines).map { line in
      Ingredient(
        section: line.section, quantity: line.quantity, unit: line.unit, item: line.item,
        note: line.note, optional: line.optional, alt: line.alt, original: line.original,
        itemKey: ingredientKey(line.item))
    }
  }
}

#if os(macOS)
  @Suite("Mac sandbox")
  struct MacSandboxTests {
    /// Sandboxed, every path the app can write resolves inside its own container, so no
    /// default location can land on a file another app owns.
    @Test("the Mac app runs sandboxed, in its own container")
    func sandboxed() {
      #expect(ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil)
      #expect(NSHomeDirectory().contains("/Library/Containers/"))
    }
  }
#endif
