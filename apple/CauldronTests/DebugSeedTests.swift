#if DEBUG
  import CauldronKit
  import Foundation
  import SwiftData
  import Testing

  @testable import Cauldron

  @MainActor
  @Suite("Debug seed")
  struct DebugSeedTests {
    @Test func todayUsesTheCanonicalDayKeyCalendar() throws {
      let zone = try #require(TimeZone(identifier: "Pacific/Auckland"))
      var buddhist = Calendar(identifier: .buddhist)
      buddhist.timeZone = zone
      let instant = try #require(
        DayKeyCalendar.make(timeZone: zone).date(
          from: DateComponents(year: 2026, month: 10, day: 10, hour: 23, minute: 59)))
      let expected = try #require(LocalDate("2026-10-10"))
      #expect(try DebugSeed.today(now: instant, calendar: buddhist) == expected)
    }

    private let today: LocalDate

    init() throws {
      today = try #require(LocalDate("2026-10-11"))
    }

    private func seeded(_ day: LocalDate? = nil) throws -> ModelContext {
      let context = ModelContext(try CauldronStore.container(.inMemory))
      try DebugSeed.populate(context, today: day ?? today)
      return context
    }

    private func recipe(_ title: String, in context: ModelContext) throws -> RecipeRecord {
      let all = try context.fetch(FetchDescriptor<RecipeRecord>())
      return try #require(all.first { $0.title.hasPrefix(title) })
    }

    // MARK: Recipes

    @Test func seedsTheFiveWebRecipes() throws {
      let context = try seeded()
      let titles = try context.fetch(FetchDescriptor<RecipeRecord>()).map(\.title).sorted()
      #expect(
        titles == [
          "Brown butter chocolate chip cookies", "Overnight oats", "Shakshuka with feta",
          "Tomato and white bean soup", "Weeknight chicken thighs with lemon and garlic",
        ])
    }

    @Test func recipeIngredientsAreParsedAndKeepTheirLine() throws {
      let context = try seeded()
      let shakshuka = try recipe("Shakshuka", in: context)
      #expect(shakshuka.ingredients.count == 12)
      let oil = shakshuka.ingredients[0]
      #expect(oil.original == "2 tbsp olive oil")
      #expect(oil.quantity == Quantity(min: 2, max: nil))
      #expect(oil.unit == .tbsp)
      #expect(oil.item == "olive oil")
      #expect(oil.itemKey == ingredientKey("olive oil"))
      let tomatoes = shakshuka.ingredients[7]
      #expect(tomatoes.unit == .can)
      #expect(tomatoes.alt == AltMeasure(quantity: Quantity(min: 28, max: nil), unit: .oz))
      #expect(shakshuka.ingredients[8].quantity == nil)
    }

    @Test func aHeadingBecomesTheSectionOfTheLinesUnderIt() throws {
      let oats = try recipe("Overnight oats", in: try seeded())
      #expect(oats.ingredients.count == 8)
      #expect(oats.ingredients[5].section == nil)
      #expect(oats.ingredients[6].section == "To serve")
      #expect(oats.ingredients[7].section == "To serve")
    }

    @Test func stepsKeepTheirTimers() throws {
      let shakshuka = try recipe("Shakshuka", in: try seeded())
      #expect(shakshuka.steps.map(\.timerSeconds) == [480, 60, 600, 360, nil])
      #expect(shakshuka.steps[4].text.hasPrefix("Scatter over the feta"))
      #expect(shakshuka.steps.allSatisfy { $0.section == nil })
    }

    @Test func recipeFactsMatchTheSource() throws {
      let context = try seeded()
      let shakshuka = try recipe("Shakshuka", in: context)
      #expect(shakshuka.servings == 4)
      #expect(shakshuka.prepMinutes == 10)
      #expect(shakshuka.cookMinutes == 25)
      #expect(shakshuka.totalMinutes == 35)
      #expect(shakshuka.macros == Macros(calories: 310, protein: 17, carbs: 18, fat: 19))
      #expect(shakshuka.macrosSource == .manual)
      #expect(shakshuka.notes == "Crusty bread for dipping is not optional in spirit.")
      let cookies = try recipe("Brown butter", in: context)
      #expect(cookies.macros == .none)
      #expect(cookies.macrosSource == nil)
      #expect(cookies.totalMinutes == 32)
    }

    @Test func tagsAreSharedAcrossRecipes() throws {
      let context = try seeded()
      let tags = try context.fetch(FetchDescriptor<TagRecord>())
      #expect(
        tags.map(\.name).sorted() == [
          "Breakfast", "Dessert", "Dinner", "Gluten-free", "Italian", "Lunch", "Middle Eastern",
          "Vegan", "Vegetarian",
        ])
      let breakfast = try #require(tags.first { $0.name == "Breakfast" })
      #expect(breakfast.kind == .meal)
      #expect(
        Set(breakfast.recipes?.map(\.title) ?? []) == ["Shakshuka with feta", "Overnight oats"])
      let vegan = try #require(tags.first { $0.name == "Vegan" })
      #expect(vegan.kind == .diet)
    }

    @Test func searchTextCoversTitleItemsAndTags() throws {
      let shakshuka = try recipe("Shakshuka", in: try seeded())
      #expect(shakshuka.searchText.contains("shakshuka with feta"))
      #expect(shakshuka.searchText.contains("olive oil"))
      #expect(shakshuka.searchText.contains("middle eastern"))
      #expect(shakshuka.searchText == shakshuka.searchText.lowercased())
    }

    // MARK: Seeding twice

    private func counts(_ context: ModelContext) throws -> [Int] {
      [
        try context.fetchCount(FetchDescriptor<RecipeRecord>()),
        try context.fetchCount(FetchDescriptor<TagRecord>()),
      ]
    }

    @Test func seedsOnlyRecipesAndTheirTags() throws {
      let context = try seeded()
      #expect(try counts(context) == [5, 9])
      #expect(try context.fetchCount(FetchDescriptor<PlanEntryRecord>()) == 0)
      #expect(try context.fetchCount(FetchDescriptor<DiaryEntryRecord>()) == 0)
      #expect(try context.fetchCount(FetchDescriptor<TargetsRecord>()) == 0)
    }

    @Test func seedsAnEmptyStoreOnly() throws {
      let context = ModelContext(try CauldronStore.container(.inMemory))
      #expect(try DebugSeed.populate(context, today: today))
      let once = try counts(context)
      #expect(once == [5, 9])

      #expect(try !DebugSeed.populate(context, today: today))
      #expect(try !DebugSeed.populate(context, today: today.adding(days: 3)))
      #expect(try counts(context) == once)
    }

    @Test func leavesAStoreWithARecipeInIt() throws {
      let context = ModelContext(try CauldronStore.container(.inMemory))
      context.insert(RecipeRecord(title: "Mine"))
      try context.save()
      let before = try counts(context)

      #expect(try !DebugSeed.populate(context, today: today))
      #expect(try counts(context) == before)
    }

    // MARK: The launch switch

    @Test func theSeedArgumentFillsAnEmptyStore() throws {
      let context = ModelContext(try CauldronStore.container(.inMemory))
      let ran = try DebugSeed.populateIfRequested(
        arguments: ["Cauldron", "-seed"], mode: .local, context: context, today: today)
      #expect(ran)
      #expect(try context.fetchCount(FetchDescriptor<RecipeRecord>()) == 5)
    }

    @Test func nothingIsSeededWithoutTheArgument() throws {
      let context = ModelContext(try CauldronStore.container(.inMemory))
      let ran = try DebugSeed.populateIfRequested(
        arguments: ["Cauldron", "-other"], mode: .local, context: context, today: today)
      #expect(!ran)
      #expect(try counts(context) == [0, 0])
    }

    @Test func nothingIsSeededUnderTestEvenWhenAsked() throws {
      let context = ModelContext(try CauldronStore.container(.inMemory))
      let ran = try DebugSeed.populateIfRequested(
        arguments: ["Cauldron", "-seed"], mode: .inMemory, context: context, today: today)
      #expect(!ran)
      #expect(try counts(context) == [0, 0])
    }

    @Test func aUITestCanSeedItsInMemoryStore() throws {
      let context = ModelContext(try CauldronStore.container(.inMemory))
      let ran = try DebugSeed.populateIfRequested(
        arguments: ["Cauldron", "-seed"],
        environment: [CauldronStore.uiTestInMemoryEnvironmentKey: "1"], mode: .inMemory,
        context: context, today: today)
      #expect(ran)
      #expect(try context.fetchCount(FetchDescriptor<RecipeRecord>()) == 5)
    }

    @Test func launchModeIsInMemoryInThisTestRun() {
      // The app wiring leans on this: a test host never seeds from its own arguments.
      #expect(CauldronStore.launchMode == .inMemory)
    }
  }
#endif
