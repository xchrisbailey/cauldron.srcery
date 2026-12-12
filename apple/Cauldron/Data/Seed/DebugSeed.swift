#if DEBUG
  import CauldronKit
  import Foundation
  import SwiftData

  /// Demo data for a debug build: five recipes, ported from `bun run --cwd packages/db seed`. It is not compiled into release
  /// builds, and it runs only when asked for, with the `-seed` launch argument.
  enum DebugSeed {
    static let launchArgument = "-seed"

    /// Fills an empty store, and returns whether it did. A store with anything in it is left
    /// alone, so running this twice, or on real data, never adds a second copy.
    @discardableResult
    static func populate(_ context: ModelContext, today: LocalDate) throws -> Bool {
      guard try isEmpty(context) else { return false }
      insertRecipes(into: context)
      try context.save()
      return true
    }

    /// Seeds when `arguments` carry `-seed`, and only into a store kept on this device: never
    /// into a synced store, where demo data would go up to iCloud. In memory it seeds only for a
    /// UI test, which opts in with the explicit UI-test contract; a unit-test host never does.
    @discardableResult
    static func populateIfRequested(
      arguments: [String], environment: [String: String] = [:], mode: CauldronStore.Mode,
      context: ModelContext, today: LocalDate
    ) throws -> Bool {
      guard arguments.contains(launchArgument) else { return false }
      let uiTest =
        mode == .inMemory && environment[CauldronStore.uiTestInMemoryEnvironmentKey] == "1"
      guard mode == .local || uiTest else { return false }
      return try populate(context, today: today)
    }

    struct SeedError: Error {
      var message: String
    }

    /// Today's Gregorian civil day in the cook's time zone.
    static func today(
      now: Date = .now, calendar: Calendar = DayKeyCalendar.current
    ) throws -> LocalDate {
      guard let today = LocalDate(now, in: calendar) else {
        throw SeedError(message: "There is no calendar day for now.")
      }
      return today
    }

    private static func isEmpty(_ context: ModelContext) throws -> Bool {
      try context.fetchCount(FetchDescriptor<RecipeRecord>()) == 0
    }

    // MARK: Recipes

    @discardableResult
    private static func insertRecipes(into context: ModelContext) -> [RecipeRecord] {
      var tags: [String: TagRecord] = [:]
      return recipes.map { seed in
        let record = RecipeRecord(title: seed.title)
        record.summary = seed.description
        record.servings = seed.servings
        record.prepMinutes = seed.prepMinutes
        record.cookMinutes = seed.cookMinutes
        record.totalMinutes = seed.prepMinutes + seed.cookMinutes
        record.notes = seed.notes
        if let macros = seed.macros {
          record.macros = macros
          record.macrosSource = .manual
        }
        record.ingredients = readIngredientBlock(seed.ingredients).map { line in
          Ingredient(
            section: line.section, quantity: line.quantity, unit: line.unit, item: line.item,
            note: line.note, optional: line.optional, alt: line.alt, original: line.original,
            itemKey: ingredientKey(line.item))
        }
        record.steps = seed.steps.map {
          Step(section: nil, text: $0.text, timerSeconds: $0.timerSeconds)
        }
        context.insert(record)

        record.tags = seed.tags.map { tag in
          let key = tag.name.lowercased()
          if let existing = tags[key] { return existing }
          let created = TagRecord(name: tag.name, kind: tag.kind)
          context.insert(created)
          tags[key] = created
          return created
        }
        record.refreshSearchText()
        return record
      }
    }
  }
#endif
