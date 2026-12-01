import SwiftUI
import Testing

@testable import Cauldron

/// Expected values are written out here on purpose: they are Bedrock's generated values for each
/// role Cauldron reads, so a Bedrock update that moves one shows up here first.
private struct Expected: Sendable, CustomTestStringConvertible {
  let name: String
  let color: Color
  let light: UInt32
  let dark: UInt32

  var testDescription: String { name }
}

private let expected: [Expected] = [
  Expected(name: "bg", color: Brand.Colors.bg, light: 0xF2F1EC, dark: 0x1F1E1C),
  Expected(name: "primary", color: Brand.Colors.primary, light: 0x3B4FD2, dark: 0x7E9AFE),
]

/// The 8-bit sRGB components the colour resolves to in an appearance.
private func resolve(_ color: Color, _ scheme: ColorScheme) -> UInt32 {
  var environment = EnvironmentValues()
  environment.colorScheme = scheme
  let resolved = color.resolve(in: environment)
  func byte(_ component: Float) -> UInt32 { UInt32((component * 255).rounded()) }
  return byte(resolved.red) << 16 | byte(resolved.green) << 8 | byte(resolved.blue)
}

@MainActor
struct BrandColorsTests {
  @Test(arguments: expected)
  fileprivate func lightMatchesBedrock(_ row: Expected) {
    #expect(resolve(row.color, .light) == row.light)
  }

  @Test(arguments: expected)
  fileprivate func darkMatchesBedrock(_ row: Expected) {
    #expect(resolve(row.color, .dark) == row.dark)
  }

  /// Tag chips follow the appearance like the semantic roles do.
  @Test func tagColoursChangeWithTheAppearance() {
    #expect(resolve(Brand.Tags.mealFill, .light) != resolve(Brand.Tags.mealFill, .dark))
    #expect(resolve(Brand.Tags.dietText, .light) != resolve(Brand.Tags.dietText, .dark))
  }
}
