import Foundation

/// Formatted preview of one saved recipe ingredient row plus the `ReminderDraft` it sends.
public struct ReminderIngredientPreview: Sendable, Hashable {
  public var measure: String?
  public var itemText: String
  public var note: String?
  public var optional: Bool
  public var draft: ReminderDraft

  public init(
    measure: String?,
    itemText: String,
    note: String?,
    optional: Bool,
    draft: ReminderDraft
  ) {
    self.measure = measure
    self.itemText = itemText
    self.note = note
    self.optional = optional
    self.draft = draft
  }

  public init?(
    ingredient: Ingredient,
    recipeTitle: String,
    factor: Double = 1,
    system: UnitSystemChoice = .asWritten
  ) {
    guard let itemText = Self.resolvedItemText(item: ingredient.item, original: ingredient.original)
    else {
      return nil
    }
    let measure = Self.formattedMeasure(for: ingredient, factor: factor, system: system)
    let trimmedNote = Self.nonEmptyTrimmed(ingredient.note)
    let trimmedRecipeTitle = Self.nonEmptyTrimmed(recipeTitle)
    let title = Self.sentenceCased(itemText)
    let notes = [measure, trimmedNote, trimmedRecipeTitle]
      .compactMap { $0 }
      .joined(separator: " · ")

    self.init(
      measure: measure,
      itemText: itemText,
      note: trimmedNote,
      optional: ingredient.optional,
      draft: ReminderDraft(title: title, notes: notes)
    )
  }

  public static func formattedMeasure(
    for ingredient: Ingredient,
    factor: Double = 1,
    system: UnitSystemChoice = .asWritten
  ) -> String? {
    guard let quantity = ingredient.quantity else { return nil }
    guard let alt = ingredient.alt else {
      return formatDisplayMeasure(quantity, unit: ingredient.unit, factor: factor, system: system)
    }

    let isContainer = ingredient.unit == nil || ingredient.unit?.dimension == .count
    if isContainer {
      let primary = formatDisplayMeasure(
        quantity,
        unit: ingredient.unit,
        factor: factor,
        system: system
      )
      let formattedAlt = formatDisplayMeasure(
        alt.quantity,
        unit: alt.unit,
        factor: 1,
        system: system
      )
      return formatDualMeasure(primary, alt: formattedAlt)
    }

    switch system {
    case .asWritten:
      let primary = formatDisplayMeasure(
        quantity,
        unit: ingredient.unit,
        factor: factor,
        system: .asWritten
      )
      let formattedAlt = formatDisplayMeasure(
        alt.quantity,
        unit: alt.unit,
        factor: factor,
        system: .asWritten
      )
      return formatDualMeasure(primary, alt: formattedAlt)
    case .metric:
      if alt.unit.system == .metric {
        return formatDisplayMeasure(
          alt.quantity,
          unit: alt.unit,
          factor: factor,
          system: .metric
        )
      }
      return formatDisplayMeasure(
        quantity,
        unit: ingredient.unit,
        factor: factor,
        system: .metric
      )
    case .us:
      if alt.unit.system == .us {
        return formatDisplayMeasure(
          alt.quantity,
          unit: alt.unit,
          factor: factor,
          system: .us
        )
      }
      return formatDisplayMeasure(
        quantity,
        unit: ingredient.unit,
        factor: factor,
        system: .us
      )
    }
  }

  public static func formatDisplayMeasure(
    _ quantity: Quantity,
    unit: UnitCode?,
    factor: Double,
    system: UnitSystemChoice
  ) -> String {
    let parts = displayMeasure(quantity, unit: unit, factor: factor, system: system)
    guard let unitLabel = expandedUnitLabel(parts.unit, forAmount: parts.amount) else {
      return parts.amount
    }
    return "\(parts.amount) \(unitLabel)"
  }

  public static func cupUnit(forAmount amount: String) -> String {
    isSingularCupAmount(amount) ? UnitCode.cup.singular : UnitCode.cup.plural
  }

  private static let rangeSeparator = JSRegex("\\s*(?:–|—|-)\\s*|\\s+to\\s+", ignoreCase: true)

  private static let singularCupFractions: Set<String> = [
    "⅛", "⅙", "¼", "⅓", "⅜", "½", "⅝", "⅔", "¾", "⅚", "⅞",
  ]

  static func isSingularCupAmount(_ amount: String) -> Bool {
    let bound = upperBound(of: amount)
    if bound == "1" || singularCupFractions.contains(bound) {
      return true
    }
    if let value = Double(bound), value.isFinite, value > 0, value <= 1 {
      return true
    }
    return false
  }

  private static func upperBound(of amount: String) -> String {
    let trimmed = amount.trimmingCharacters(in: .whitespacesAndNewlines)
    let parts = rangeSeparator.split(trimmed)
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }
    return parts.last ?? trimmed
  }

  private static func formatDualMeasure(_ primary: String, alt formattedAlt: String) -> String {
    formattedAlt == primary ? primary : "\(primary) (\(formattedAlt))"
  }

  private static func expandedUnitLabel(_ unitLabel: String?, forAmount amount: String) -> String? {
    guard unitLabel == UnitCode.cup.abbreviation else { return unitLabel }
    return cupUnit(forAmount: amount)
  }

  static func nonEmptyTrimmed(_ text: String?) -> String? {
    guard let text else { return nil }
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
  }

  static func resolvedItemText(item: String, original: String) -> String? {
    nonEmptyTrimmed(item) ?? nonEmptyTrimmed(original)
  }

  private static func sentenceCased(_ text: String) -> String {
    guard let index = text.firstIndex(where: { !$0.isWhitespace }) else {
      return text
    }
    let first = text[index]
    let nextIndex = text.index(after: index)
    return String(text[..<index]) + String(first).uppercased() + String(text[nextIndex...])
  }
}
