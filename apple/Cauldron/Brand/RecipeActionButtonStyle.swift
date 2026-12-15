import Bedrock
import SwiftUI

/// The look of a button inside a page's content: `primary` is the one filled in `primary`,
/// `secondary` sits on a `bgSubtle` plate with a `borderStrong` outline, and `quiet` is bare
/// text for the actions that should stay reachable without competing. Floating buttons use the
/// glass styles instead.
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
      .multilineTextAlignment(.center)
      .padding(.horizontal, kind == .quiet ? Space.s2 : Space.s4)
      .padding(.vertical, Space.s2)
      .frame(minWidth: 44, minHeight: 44)
      // Plates share a row's width; quiet text keeps its own and wraps on to the next line.
      .frame(maxWidth: kind == .quiet ? nil : .infinity)
      .foregroundStyle(foreground)
      .background {
        RoundedRectangle(cornerRadius: Radius.md)
          .fill(fill)
          .stroke(border, lineWidth: 1)
      }
      .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
      .contentShape(.rect(cornerRadius: Radius.md))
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

  private var border: Color {
    switch kind {
    case .secondary: Brand.Colors.borderStrong
    case .primary, .quiet: .clear
    }
  }
}
