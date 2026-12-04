import Bedrock
import SwiftUI

extension Brand.Fonts {
  /// The numeric `wght` value for a Bedrock weight, for the variable Geist files.
  static func weightValue(_ weight: Font.Weight) -> CGFloat {
    switch weight {
    case .ultraLight: 100
    case .thin: 200
    case .light: 300
    case .medium: 500
    case .semibold: 600
    case .bold: 700
    case .heavy: 800
    case .black: 900
    default: 400
    }
  }

  /// The Geist family a Bedrock style draws from.
  static func family(for style: TypeStyle) -> Family {
    style.role == .mono ? .mono : .ui
  }

  /// A CoreText font for a Bedrock style, for drawing outside SwiftUI (the printout). `size`
  /// overrides the style's own, for paper.
  static func ctFont(_ style: TypeStyle, size: CGFloat? = nil) -> CTFont {
    ctFont(family(for: style), size: size ?? style.size, weight: weightValue(style.weight))
  }
}

extension Font {
  /// A Bedrock style as a `Font`, for attributed text, where `.bedrockType(_:)` can't reach a
  /// run. `size` is the already-scaled size, as from a `@ScaledMetric` on the style's own.
  static func brand(_ style: TypeStyle, size: CGFloat? = nil) -> Font {
    Brand.Fonts.register()
    return Font(Brand.Fonts.ctFont(style, size: size))
  }
}

extension View {
  /// Times, and the countdown in Cook mode: Bedrock's `display` (or `title3` when compact)
  /// size in Geist Mono, scaling with Dynamic Type and Bold Text.
  func brandTimerFace(compact: Bool = false) -> some View {
    bedrockType(compact ? .title3.numeric : .display.numeric)
      .monospacedDigit()
  }
}

/// A quantity and its unit, both in Bedrock's `code` style (Geist Mono): the value in the
/// current text colour, the unit in `textMuted`.
struct QuantityText: View {
  let value: String
  let unit: String?

  init(_ value: String, unit: String? = nil) {
    self.value = value
    self.unit = unit
  }

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: Space.s1) {
      Text(verbatim: value).bedrockType(.code)
      if let unit {
        Text(verbatim: unit).bedrockType(.code).foregroundStyle(Brand.Colors.textMuted)
      }
    }
    .accessibilityElement(children: .combine)
  }
}
