import Bedrock
import SwiftUI

/// Liquid Glass, kept to what floats over the page (AGENTS.md B6). The system already draws the
/// tab bar, the toolbars, the sidebar and sheets in glass; a page's own rows and cards stay on
/// Bedrock surfaces, so glass only ever means "this sits above what you're reading".
extension View {
  /// A floating surface of plain glass: for a notice with Undo, or a badge over the page. The
  /// glass brings its own edge and shadow, and stays untinted, since only the primary action is
  /// tinted.
  func brandFloatingGlass<S: Shape>(in shape: S, interactive: Bool = false) -> some View {
    glassEffect(.regular.interactive(interactive), in: shape)
  }
}

extension View {
  /// The one primary action, floating: tinted Liquid Glass in `primary`, with its label in
  /// `onPrimary` so it keeps its contrast in dark, where the system's white would not.
  func brandProminentGlass() -> some View {
    buttonStyle(BrandProminentGlassStyle())
      .tint(Brand.Colors.primary)
  }
}

/// `.glassProminent` with the label drawn in `onPrimary`. The system style ignores a foreground
/// set from outside, so the label is coloured before the style sees it.
private struct BrandProminentGlassStyle: PrimitiveButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    Button(role: configuration.role, action: configuration.trigger) {
      configuration.label.foregroundStyle(Brand.Colors.onPrimary)
    }
    .buttonStyle(.glassProminent)
  }
}

/// The shape every floating notice takes.
enum BrandGlassShape {
  static let notice = RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
}
