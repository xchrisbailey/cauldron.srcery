import Foundation

// What the cook types into the editor's small correction fields, read the way the web editor
// reads them (`parseQuantity` in `recipe-form.ts`, the timer field in `StepRows.tsx`).

/// A quantity typed by hand, as "1 1/2", "½", "2-3" or "3".
public enum QuantityEntry: Sendable, Hashable {
  /// Nothing typed: the line has no amount.
  case blank
  case value(Quantity)
  /// Something that isn't an amount.
  case invalid
}

/// Reads a typed quantity with the ingredient line parser, so the field accepts what a line
/// does. A blank field is no amount at all; anything the parser doesn't take as a lone amount
/// is invalid.
public func readQuantityEntry(_ text: String) -> QuantityEntry {
  let typed = text.jsTrimmed()
  if typed.isEmpty { return .blank }
  let parsed = parseIngredientLine("\(typed) x")
  guard let quantity = parsed.quantity, parsed.item == "x" else { return .invalid }
  return .value(quantity)
}

/// A quantity as the correction field shows it: fractions for most units, and a plain hyphen
/// in a range so it can be typed back.
public func quantityEntryText(_ quantity: Quantity, unit: UnitCode?) -> String {
  formatQuantity(quantity, unit: unit).replacingOccurrences(of: "–", with: "-")
}

extension UnitCode {
  /// How the editor names a unit in a chip or a picker: its short form, or its name when it
  /// has none (`unitLabel` in `IngredientRows.tsx`).
  public var editorLabel: String { abbreviation ?? singular }
}

/// A decimal number typed in `locale`'s own way, rewritten with a point for parsing; nil when it
/// can't be one. Only the locale's decimal separator is taken: a comma when the locale writes
/// "12,5", a point otherwise. The other mark is never read as anything, because it is the
/// locale's grouping separator and "1,500" in a point locale or "1.000" in a comma locale would
/// otherwise be misread as 1.5 or 1. So in a point locale any comma makes the text invalid, and
/// in a comma locale any point does, as does a second comma. Whole-number fields don't use this.
public func localDecimalText(_ text: String, locale: Locale) -> String? {
  let typed = text.jsTrimmed()
  guard locale.decimalSeparator == "," else { return typed.contains(",") ? nil : typed }
  guard !typed.contains("."), typed.filter({ $0 == "," }).count <= 1 else { return nil }
  return typed.replacingOccurrences(of: ",", with: ".")
}

/// A decimal number typed in `locale`'s own way (`localDecimalText`); nil for blank text or
/// anything that isn't a number.
public func readLocalDecimal(_ text: String, locale: Locale) -> Double? {
  localDecimalText(text, locale: locale).flatMap { Double($0) }
}

/// `number` as a field shows it in `locale`, so that `readLocalDecimal` reads back the same
/// number: written as Swift writes it, with the point swapped for the locale's comma.
public func localDecimalField(_ number: Double, locale: Locale) -> String {
  let text = number == number.rounded() && abs(number) < 1e15 ? String(Int(number)) : String(number)
  return locale.decimalSeparator == "," ? text.replacingOccurrences(of: ".", with: ",") : text
}

/// What a step's timer field says after a change.
public enum StepTimerEntry: Sendable, Hashable {
  /// Blank, zero or negative: the step has no timer.
  case clear
  /// The timer's length, at most `RecipeLimits.timerSeconds`.
  case set(seconds: Int)
  /// Not a number: the timer stays as it was until the cook types one.
  case unchanged
}

/// Reads minutes typed into a step's timer field. A blank or non-positive entry removes the
/// timer; a number becomes seconds, rounded, and is held to the limit (`StepRows.tsx`). The
/// decimal separator is `locale`'s own (`localDecimalText`); text with the other mark is not a
/// number.
public func readStepTimerEntry(minutes text: String, locale: Locale) -> StepTimerEntry {
  guard let typed = localDecimalText(text, locale: locale) else { return .unchanged }
  let value = jsNumber(typed)
  if typed.isEmpty || value <= 0 { return .clear }
  guard value.isFinite else { return .unchanged }
  let seconds = jsRound(value * 60)
  return .set(seconds: Int(min(seconds, Double(RecipeLimits.timerSeconds))))
}

/// A timer's length in minutes as the field shows it in `locale`: "25", "1.5" for ninety
/// seconds or "0.75" for forty-five ("1,5" where the locale writes a decimal comma). Two decimal
/// places are always within 0.3 s, so `readStepTimerEntry` reads back the same seconds, and a
/// timer of one second shows as "0.02" rather than "0" (#332).
public func stepTimerMinutesText(_ seconds: Int?, locale: Locale) -> String {
  guard let seconds else { return "" }
  let text = jsString(jsRound(Double(seconds) / 60 * 100) / 100)
  return locale.decimalSeparator == "," ? text.replacingOccurrences(of: ".", with: ",") : text
}
