import CauldronKit
import Foundation
import SwiftData

/// Turns what the store holds into the export format. Reads only; nothing is saved. The retired
/// planner and tracker models (#282) are not exported.
///
/// Where duplicates exist the winning row is the one exported, by the same rule the app reads
/// with (`Deduplication.keeper`), so an export shows what the cook sees. Photos are listed
/// without a `file`: the exporter fills that in as it writes each image.
enum ExportMapping {
  struct Mapped {
    var document: CauldronExport
    /// Rows and values left out because they can't be written: a day that isn't a real day,
    /// a number that isn't finite, or an ingredient or step list that can't be read. The app
    /// never writes one, so each is a store damaged some other way, and the export says so
    /// rather than hiding it.
    var skipped: Int
  }

  /// Counts what the export had to leave out.
  private final class Tally {
    var skipped = 0
  }

  static func document(
    from context: ModelContext, exportedAt: Date, appVersion: String?
  ) throws -> Mapped {
    let tally = Tally()
    /// Maps rows that can be written, counting the ones that can't: a day that can't be read,
    /// or a number the row can't do without that isn't finite.
    func keeping<Row, Out>(_ rows: [Row], _ map: (Row) -> Out?) -> [Out] {
      let mapped = rows.compactMap(map)
      tally.skipped += rows.count - mapped.count
      return mapped
    }
    // A recipe can point at either copy of a duplicate tag; the file names the winner.
    let allTags = try context.fetch(FetchDescriptor<TagRecord>())
    let tags = Deduplication.winners(of: allTags) { $0.name.lowercased() }
    let winnerByName = Dictionary(
      tags.map { ($0.name.lowercased(), $0.id) }, uniquingKeysWith: { first, _ in first })
    let winnerOfTag = Dictionary(
      allTags.compactMap { tag in winnerByName[tag.name.lowercased()].map { (tag.id, $0) } },
      uniquingKeysWith: { first, _ in first })

    var document = CauldronExport(
      exportedAt: ms(exportedAt), app: ExportedApp(name: "Cauldron", version: appVersion))

    document.recipes = try context.fetch(FetchDescriptor<RecipeRecord>())
      .sorted(by: created)
      .map { recipe(from: $0, winnerOfTag: winnerOfTag, tally: tally) }
    document.photos = try context.fetch(FetchDescriptor<PhotoRecord>())
      .sorted(by: created)
      .map {
        ExportedPhoto(
          id: $0.id, recipeId: $0.recipe?.id, file: nil, width: $0.width, height: $0.height,
          createdAt: ms($0.createdAt))
      }
    document.tags = tags.sorted(by: created).map {
      ExportedTag(
        id: $0.id, name: $0.name, kind: $0.kindRaw, createdAt: ms($0.createdAt),
        updatedAt: ms($0.updatedAt))
    }

    let cooks = Deduplication.winners(of: try context.fetch(FetchDescriptor<CookRecord>())) {
      cook in cook.recipe.map { "\($0.id.uuidString)|\(cook.cookedOnKey)" }
    }
    document.cooks = keeping(cooks.sorted(by: created)) { cook in
      cook.cookedOn.map {
        ExportedCook(
          id: cook.id, recipeId: cook.recipe?.id, cookedOn: $0, createdAt: ms(cook.createdAt))
      }
    }

    document.preferences = try context.current(PreferencesRecord.self).map {
      ExportedPreferences(
        id: $0.id, unitSystem: $0.unitSystemRaw,
        createdAt: ms($0.createdAt), updatedAt: ms($0.updatedAt))
    }
    return Mapped(document: document, skipped: tally.skipped)
  }

  // MARK: Pieces

  private static func recipe(
    from recipe: RecipeRecord, winnerOfTag: [UUID: UUID], tally: Tally
  ) -> ExportedRecipe {
    // Read from the stored JSON as the export's own types, not through `recipe.ingredients`,
    // which only knows the units this build has. A line from a newer build keeps its unit.
    var tagIds: [UUID] = []
    for tag in recipe.tags ?? [] {
      let id = winnerOfTag[tag.id] ?? tag.id
      if !tagIds.contains(id) { tagIds.append(id) }
    }
    let ingredients = StoredJSON.decodeList(ExportedIngredient.self, from: recipe.ingredientsData)
    let steps = StoredJSON.decodeList(ExportedStep.self, from: recipe.stepsData)
    // A list with a line (or all of it) that can't be read is exported as far as it reads.
    if !ingredients.complete { tally.skipped += 1 }
    if !steps.complete { tally.skipped += 1 }
    return ExportedRecipe(
      id: recipe.id, title: recipe.title, summary: recipe.summary, notes: recipe.notes,
      servings: recipe.servings, prepMinutes: recipe.prepMinutes, cookMinutes: recipe.cookMinutes,
      totalMinutes: recipe.totalMinutes,
      source: ExportedSource(
        platform: recipe.sourcePlatformRaw, url: recipe.sourceURL, author: recipe.sourceAuthor,
        fetchedAt: recipe.sourceFetchedAt.map(ms)),
      macros: macros(recipe.calories, recipe.protein, recipe.carbs, recipe.fat, tally),
      macrosSource: recipe.macrosSourceRaw, macrosPending: recipe.macrosPending,
      ingredients: ingredients.values, steps: steps.values,
      tagIds: tagIds, lastCookedOn: recipe.lastCookedOn, deletedAt: recipe.deletedAt.map(ms),
      createdAt: ms(recipe.createdAt), updatedAt: ms(recipe.updatedAt))
  }

  private static func ms(_ date: Date) -> Date { ExportCoding.milliseconds(date) }

  /// A number the file can hold: JSON has no NaN or infinity, and one in the store would fail
  /// the whole export. It is left out, and counted.
  private static func finite(_ value: Double?, _ tally: Tally) -> Double? {
    guard let value else { return nil }
    guard value.isFinite else {
      tally.skipped += 1
      return nil
    }
    return value
  }

  private static func macros(
    _ calories: Double?, _ protein: Double?, _ carbs: Double?, _ fat: Double?, _ tally: Tally
  ) -> ExportedMacros {
    ExportedMacros(
      calories: finite(calories, tally), protein: finite(protein, tally),
      carbs: finite(carbs, tally), fat: finite(fat, tally))
  }

  private static func created<Row: HasCreatedAt>(_ a: Row, _ b: Row) -> Bool {
    (a.createdAt, a.id.uuidString) < (b.createdAt, b.id.uuidString)
  }
}

/// Rows that can be put in the order they were made.
private protocol HasCreatedAt {
  var id: UUID { get }
  var createdAt: Date { get }
}

extension RecipeRecord: HasCreatedAt {}
extension PhotoRecord: HasCreatedAt {}
extension TagRecord: HasCreatedAt {}
extension CookRecord: HasCreatedAt {}

extension Deduplication {
  /// The rows the app would show: one per `key`, chosen by `keeper(of:)`. A row whose key is
  /// nil stands alone, as it does in `tidy`.
  static func winners<Row: Deduplicated>(of rows: [Row], key: (Row) -> String?) -> [Row] {
    var groups: [String: [Row]] = [:]
    var alone: [Row] = []
    for row in rows {
      if let key = key(row) { groups[key, default: []].append(row) } else { alone.append(row) }
    }
    return alone + groups.values.compactMap { keeper(of: $0) }
  }
}
