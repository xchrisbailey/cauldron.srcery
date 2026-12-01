import Bedrock
import SwiftUI

#if canImport(UIKit)
  import UIKit
#elseif canImport(AppKit)
  import AppKit
#endif

extension Brand {
  /// Cauldron's colours: Bedrock's semantic tokens, each resolving to its light or dark value
  /// from the current appearance. Bedrock holds every raw value; the app reads them only
  /// through here. Use the semantic roles for all standard UI, and `Brand.Tags` (Bedrock's raw
  /// ramps) only for tag chips and illustration.
  enum Colors {
    /// The page canvas (warm paper).
    static let bg = Bedrock.Colors.bg
    /// Cards, grouped rows and sheets.
    static let bgSurface = Bedrock.Colors.bgSurface
    /// Input fills, neutral chips, secondary button fills.
    static let bgSubtle = Bedrock.Colors.bgSubtle
    /// Wells, photo placeholders, tracks.
    static let bgMuted = Bedrock.Colors.bgMuted
    /// Hairlines and card outlines.
    static let border = Bedrock.Colors.border
    /// Input and control outlines.
    static let borderStrong = Bedrock.Colors.borderStrong
    /// Body text.
    static let text = Bedrock.Colors.text
    /// Secondary text, captions and the unit beside a quantity.
    static let textMuted = Bedrock.Colors.textMuted
    /// Placeholders, disabled and done states. Never essential text.
    static let textSubtle = Bedrock.Colors.textSubtle
    /// The one primary action, links, selection, step numbers, timers.
    static let primary = Bedrock.Colors.primary
    /// Text and icons on a `primary` fill.
    static let onPrimary = Bedrock.Colors.onPrimary
    /// Selected rows, timer pills.
    static let primarySubtle = Bedrock.Colors.primarySubtle
    /// Primary-tinted text on `primarySubtle` or `bg`.
    static let primaryText = Bedrock.Colors.primaryText
    /// Highlights and empty states. Never text.
    static let accent = Bedrock.Colors.accent
    /// Healthy states, such as iCloud syncing.
    static let success = Bedrock.Colors.success
    static let successSubtle = Bedrock.Colors.successSubtle
    static let successText = Bedrock.Colors.successText
    /// Something to check: a field to confirm, a missing key. Fills and icons only.
    static let warning = Bedrock.Colors.warning
    static let warningSubtle = Bedrock.Colors.warningSubtle
    static let warningText = Bedrock.Colors.warningText
    /// Errors, a timer that's done, destructive actions.
    static let danger = Bedrock.Colors.danger
    static let dangerSubtle = Bedrock.Colors.dangerSubtle
    static let dangerText = Bedrock.Colors.dangerText
  }

  /// Tag chip colours, from Bedrock's raw ramps: clay for meals, teal for diets. Plain tags use
  /// the semantic `bgSubtle` and `text`.
  enum Tags {
    static let mealFill = adaptive(light: Palette.clay100, dark: Palette.clay900)
    static let mealText = adaptive(light: Palette.clay700, dark: Palette.clay300)
    static let dietFill = adaptive(light: Palette.teal100, dark: Palette.teal900)
    static let dietText = adaptive(light: Palette.teal700, dark: Palette.teal300)

    /// A colour that follows the appearance, as Bedrock's own semantic colours do.
    private static func adaptive(light: Color, dark: Color) -> Color {
      #if canImport(UIKit)
        Color(
          uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light)
          })
      #elseif canImport(AppKit)
        Color(
          nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
              ? NSColor(dark) : NSColor(light)
          })
      #else
        light
      #endif
    }
  }
}
