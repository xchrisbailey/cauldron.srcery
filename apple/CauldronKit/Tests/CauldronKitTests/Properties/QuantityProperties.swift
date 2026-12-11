import CauldronKit
import Foundation
import TearPBT
import TearPBTSwiftTesting
import Testing

@Suite("Quantity properties")
struct QuantityProperties {
  /// The correction field shows `quantityEntryText`; reading it back and showing it again must
  /// not drift, or the field rewrites an amount the cook never touched.
  @Test(.tearProperty())
  func quantityFieldIsStable() throws {
    try checkProperty(Gen.tuple(Gens.quantity, Gens.unit)) { cx, pair in
      let (quantity, unit) = pair
      let text = quantityEntryText(quantity, unit: unit)
      cx.collect(text.contains("-") ? "range" : "single")
      guard case .value(let read) = readQuantityEntry(text) else {
        try cx.fail("\(text.debugDescription) for \(quantity) does not read back")
      }
      let again = quantityEntryText(read, unit: unit)
      try cx.assert(again == text, "\(text.debugDescription) read as \(read) shows as \(again)")
    }
  }

  /// A scaled or converted amount stays close to the real one: the label is read back and
  /// compared in millilitres or grams.
  @Test(.tearProperty())
  func displayedMeasureIsClose() throws {
    let units = Gen.constantFrom(
      UnitCode.tsp, .tbsp, .cup, .flOz, .quart, .ml, .l, .g, .kg, .oz, .lb)
    let systems = Gen.constantFrom(UnitSystemChoice.asWritten, .metric, .us)
    let factors = Gen.constantFrom(0.25, 0.5, 1, 1.5, 2, 3, 4)
    let value = Gen.int(in: 1...400).map { Double($0) / 8 }
    try checkProperty(Gen.tuple(value, units, factors, systems)) { cx, input in
      let (value, unit, factor, system) = input
      let parts = displayMeasure(
        Quantity(min: value, max: nil), unit: unit, factor: factor, system: system)
      // Below a pinch there is no unit to read back.
      guard let label = parts.unit else { return }
      guard let shownUnit = lookupUnit(label),
        case .value(let shown) = readQuantityEntry(parts.amount)
      else { try cx.fail("cannot read \(parts)") }
      cx.collect("\(system)")
      let truth = value * factor * unit.factor
      let amount = shown.min * shownUnit.factor
      // Fractions round to the nearest eighth of the shown unit; metric rounds to 5 from 100.
      let slack = max(truth * 0.05, shownUnit.factor / 16 + 0.5)
      try cx.assert(
        abs(amount - truth) <= slack,
        "\(value) \(unit) x\(factor) in \(system) shows \(parts.amount) \(label), truth \(truth)")
    }
  }

  /// A measure the app shows, typed back in as an ingredient line, reads as the same measure.
  @Test(.tearProperty())
  func shownMeasureReparses() throws {
    try checkProperty(Gen.tuple(Gens.quantity, Gens.unit)) { cx, pair in
      let (quantity, unit) = pair
      guard quantity.min > 0 else { return }
      let parts = measureParts(quantity, unit: unit)
      guard parts.amount != Copy.quantities.pinch.text else { return }
      let line = (parts.unit.map { "\(parts.amount) \($0)" } ?? parts.amount) + " flour"
      guard case .value(let amount) = readQuantityEntry(parts.amount) else {
        try cx.fail("amount \(parts.amount) is unreadable")
      }
      cx.collect(unit.map { "\($0.dimension)" } ?? "bare")
      let parsed = parseIngredientLine(line)
      try cx.assert(
        parsed.unit == parts.unit.flatMap(lookupUnit) && parsed.quantity == amount
          && parsed.item == "flour",
        "\(line.debugDescription) parsed as \(String(describing: parsed.quantity)) "
          + "\(String(describing: parsed.unit)) \(parsed.item.debugDescription)")
    }
  }
}
