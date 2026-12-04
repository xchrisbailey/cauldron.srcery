import Bedrock
import CauldronKit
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
      .multilineTextAlignment(.center)
      .padding(.horizontal, Space.s4)
      .padding(.vertical, Space.s2)
      .frame(minWidth: 44, minHeight: 44)
      .foregroundStyle(Brand.Colors.onPrimary)
      .background(Brand.Colors.primary, in: .rect(cornerRadius: Radius.md))
      .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
      .contentShape(.rect(cornerRadius: Radius.md))
  }
}

extension ButtonStyle where Self == BrandProminentButtonStyle {
  /// The filled button for a screen's main action.
  static var brandProminent: BrandProminentButtonStyle { BrandProminentButtonStyle() }
}

#Preview("Light") {
  Button {
  } label: {
    Text(verbatim: Copy.recipes.conjure.text)
  }
  .buttonStyle(.brandProminent)
  .padding(Space.s4)
  .background(Brand.Colors.bg)
  .bedrockFontSet(.geist)
  .preferredColorScheme(.light)
}

#Preview("Dark") {
  Button {
  } label: {
    Text(verbatim: Copy.recipes.conjure.text)
  }
  .buttonStyle(.brandProminent)
  .padding(Space.s4)
  .background(Brand.Colors.bg)
  .bedrockFontSet(.geist)
  .preferredColorScheme(.dark)
}
