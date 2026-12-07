import Foundation

/// Pure selection & snapshot model for reviewing saved recipe ingredients before sending to Reminders.
public struct RemindersReviewSelection: Sendable, Hashable {
  public let recipeTitle: String
  public let factor: Double
  public var system: UnitSystemChoice
  public let canRewriteIngredients: Bool
  public let rows: [RemindersReviewRow]
  public let sections: [RemindersReviewSection]
  public private(set) var selectedIDs: Set<Int>

  public init(
    ingredients: [Ingredient],
    recipeTitle: String,
    factor: Double = 1,
    system: UnitSystemChoice = .asWritten,
    canRewriteIngredients: Bool = true
  ) {
    self.recipeTitle = recipeTitle
    self.factor = factor
    self.system = system
    self.canRewriteIngredients = canRewriteIngredients

    var builtRows: [RemindersReviewRow] = []
    var initialSelection: Set<Int> = []
    for ingredient in ingredients {
      guard
        ReminderIngredientPreview(
          ingredient: ingredient,
          recipeTitle: recipeTitle,
          factor: factor,
          system: system
        ) != nil
      else {
        continue
      }
      let rowID = builtRows.count
      let row = RemindersReviewRow(id: rowID, ingredient: ingredient)
      builtRows.append(row)
      if !ingredient.optional {
        initialSelection.insert(rowID)
      }
    }
    self.rows = builtRows
    self.sections = Self.groupSections(from: builtRows)
    self.selectedIDs = initialSelection
  }

  public static func hasSendableIngredients(_ ingredients: [Ingredient]) -> Bool {
    ingredients.contains {
      ReminderIngredientPreview.resolvedItemText(item: $0.item, original: $0.original) != nil
    }
  }

  public var selectedCount: Int {
    selectedIDs.count
  }

  public var totalCount: Int {
    rows.count
  }

  public var allSelected: Bool {
    totalCount > 0 && selectedCount == totalCount
  }

  private static func groupSections(from rows: [RemindersReviewRow]) -> [RemindersReviewSection] {
    var result: [RemindersReviewSection] = []
    var currentHeading: String?
    var currentRows: [RemindersReviewRow] = []

    for row in rows {
      if currentRows.isEmpty {
        currentHeading = row.section
        currentRows = [row]
      } else if row.section == currentHeading {
        currentRows.append(row)
      } else {
        result.append(
          RemindersReviewSection(id: result.count, heading: currentHeading, rows: currentRows)
        )
        currentHeading = row.section
        currentRows = [row]
      }
    }

    if !currentRows.isEmpty {
      result.append(
        RemindersReviewSection(id: result.count, heading: currentHeading, rows: currentRows)
      )
    }
    return result
  }

  public func isSelected(rowID: Int) -> Bool {
    selectedIDs.contains(rowID)
  }

  public mutating func toggle(rowID: Int) {
    guard rows.contains(where: { $0.id == rowID }) else { return }
    if selectedIDs.contains(rowID) {
      selectedIDs.remove(rowID)
    } else {
      selectedIDs.insert(rowID)
    }
  }

  public mutating func setSelected(_ isSelected: Bool, rowID: Int) {
    guard rows.contains(where: { $0.id == rowID }) else { return }
    if isSelected {
      selectedIDs.insert(rowID)
    } else {
      selectedIDs.remove(rowID)
    }
  }

  public mutating func selectAll() {
    selectedIDs = Set(rows.map(\.id))
  }

  public mutating func deselectAll() {
    selectedIDs.removeAll()
  }

  public mutating func toggleAll() {
    if selectedCount == totalCount {
      deselectAll()
    } else {
      selectAll()
    }
  }

  public func preview(
    for row: RemindersReviewRow,
    system overrideSystem: UnitSystemChoice? = nil
  ) -> ReminderIngredientPreview {
    let targetSystem = overrideSystem ?? system
    if let built = ReminderIngredientPreview(
      ingredient: row.ingredient,
      recipeTitle: recipeTitle,
      factor: factor,
      system: targetSystem
    ) {
      return built
    }
    // Unreachable for rows constructed by init, which drops blank lines.
    return ReminderIngredientPreview(
      measure: nil,
      itemText: "",
      note: nil,
      optional: row.optional,
      draft: ReminderDraft(title: "", notes: "")
    )
  }

  public func drafts(for system: UnitSystemChoice) -> [ReminderDraft] {
    rows.compactMap { row in
      guard selectedIDs.contains(row.id) else { return nil }
      return preview(for: row, system: system).draft
    }
  }

  public func drafts() -> [ReminderDraft] {
    drafts(for: system)
  }
}
