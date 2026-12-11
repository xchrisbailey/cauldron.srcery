import CauldronKit
import Foundation
import TearPBT

// Shared generators for the property tests. Inputs stay small and close together so
// boundaries and collisions come up often.

enum Gens {
  /// Amounts a cook types: eighths and thirds, small decimals, and large whole numbers.
  static let amount: Gen<Double> = Gen.frequency([
    (weight: 3, gen: Gen.int(in: 0...80).map { Double($0) / 8 }),
    (weight: 2, gen: Gen.int(in: 0...30).map { Double($0) / 3 }),
    (weight: 2, gen: Gen.int(in: 0...2000).map { Double($0) / 100 }),
    (weight: 1, gen: Gen.int(in: 0...5000).map { Double($0) }),
  ])

  /// A single amount, or a range whose end is not before its start.
  static let quantity: Gen<Quantity> = Gen.record { d in
    let low = try d.draw(amount)
    let isRange = try d.draw(.bool(p: 0.3))
    let span = try d.draw(amount)
    return Quantity(min: low, max: isRange ? low + span : nil)
  }

  static let unit: Gen<UnitCode?> = Gen.option(
    Gen.constantFrom(
      .tsp, .tbsp, .cup, .flOz, .pint, .quart, .gallon, .ml, .l, .g, .kg, .oz, .lb,
      .pinch, .clove, .can, .slice, .bunch, .sprig, .stick, .piece, .package))

  /// A moment the export may hold: mostly this century, sometimes anything from year 1 to the
  /// largest the format writes.
  static let moment: Gen<Date> = Gen.frequency([
    (weight: 4, gen: Gen.int64(in: 946_684_800_000...4_102_444_800_000)),
    (weight: 1, gen: Gen.int64(in: -62_135_769_600_000...99_999_999_999_999)),
  ]).map { Date(timeIntervalSince1970: Double($0) / 1000) }

  static let text: Gen<String> = Gen.string(maxLength: 12)
}
