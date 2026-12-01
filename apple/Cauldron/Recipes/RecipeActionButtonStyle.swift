import Bedrock
import SwiftUI

/// The look of a button inside a page's content: `primary` is the one filled in `primary`,
/// `secondary` sits on a `bgSubtle` plate, and `quiet` is bare text for the actions that should
/// stay reachable without competing. Floating buttons use the glass styles instead.
struct RecipeActionButtonStyle: ButtonStyle {
  enum Kind { case primary, secondary, quiet }

  let kind: Kind
  @Environment(\.isEnabled) private var isEnabled

  init(_ kind: Kind = .secondary) {
    self.kind = kind
  }

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .bedrockType(.callout)
      .lineLimit(1)
      // Asks for the whole label, so a row of buttons that can't fit stacks instead.
      .fixedSize(horizontal: true, vertical: false)
      .padding(.horizontal, kind == .quiet ? Space.s2 : Space.s4)
      .frame(minHeight: 44)
      // Plates share a row's width; quiet text keeps its own and wraps on to the next line.
      .frame(maxWidth: kind == .quiet ? nil : .infinity)
      .foregroundStyle(foreground)
      .background(fill, in: RoundedRectangle(cornerRadius: Radius.md))
      .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
      .contentShape(RoundedRectangle(cornerRadius: Radius.md))
  }

  private var foreground: Color {
    switch kind {
    case .primary: Brand.Colors.onPrimary
    case .secondary, .quiet: Brand.Colors.text
    }
  }

  private var fill: Color {
    switch kind {
    case .primary: Brand.Colors.primary
    case .secondary: Brand.Colors.bgSubtle
    case .quiet: Color.clear
    }
  }
}
