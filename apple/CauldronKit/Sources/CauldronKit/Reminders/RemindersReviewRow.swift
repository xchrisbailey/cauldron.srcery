import Foundation

/// A single non-empty snapshotted ingredient row in the Reminders review sheet.
public struct RemindersReviewRow: Sendable, Hashable, Identifiable, Sectioned {
  public let id: Int
  public let ingredient: Ingredient

  public var section: String? {
    guard let raw = ingredient.section else { return nil }
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
  }

  public var optional: Bool {
    ingredient.optional
  }

  public init(id: Int, ingredient: Ingredient) {
    self.id = id
    self.ingredient = ingredient
  }
}
