import Bedrock
import SwiftUI

/// The filled button for a screen's one primary action in content: `onPrimary` text on
/// `primary`, in both appearances.
///
/// Use it instead of the system's prominent bordered style. Inside a `Form` or `List` that draws its
/// label in the tint, which is also its fill, so the text vanishes. Floating buttons use
/// `.glassProminent` instead.
struct BrandProminentButtonStyle: ButtonStyle {
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .bedrockType(.callout)
      .fontWeight(.semibold)
      .lineLimit(1)
      .padding(.horizontal, Space.s4)
      .frame(minHeight: 44)
      .foregroundStyle(Brand.Colors.onPrimary)
      .background(Brand.Colors.primary, in: Capsule())
      .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
      .contentShape(Capsule())
  }
}

extension ButtonStyle where Self == BrandProminentButtonStyle {
  /// The filled button for a screen's main action.
  static var brandProminent: BrandProminentButtonStyle { BrandProminentButtonStyle() }
}
