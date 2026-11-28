import SwiftUI

/// Liquid Glass, kept to what floats over the page. The system already draws the tab bar, the
/// toolbars, the sidebar and sheets in glass; a page's own rows, cards and plates stay solid
/// Catppuccin, so glass only ever means "this sits above what you're reading".
extension View {
  /// A floating surface of glass, warmed with a little `mantle` so it reads as the brand's and
  /// not the system's grey: for a notice with Undo, or a badge over the page. The glass brings
  /// its own edge and shadow, so neither is drawn here.
  func brandFloatingGlass<S: Shape>(in shape: S, interactive: Bool = false) -> some View {
    glassEffect(
      .regular.tint(Brand.Colors.mantle.opacity(0.5)).interactive(interactive), in: shape)
  }
}

/// The shape every floating notice takes.
enum BrandGlassShape {
  static let notice = RoundedRectangle(cornerRadius: 18, style: .continuous)
}
