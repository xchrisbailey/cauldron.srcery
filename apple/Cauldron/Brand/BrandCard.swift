import Bedrock
import SwiftUI

extension View {
  /// A card on the page: `bgSurface` with a `border` hairline and the `lg` radius, and no
  /// shadow, since only floating layers cast one.
  func brandCard(padding: CGFloat = Space.s4) -> some View {
    self
      .padding(padding)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Brand.Colors.bgSurface, in: RoundedRectangle(cornerRadius: Radius.lg))
      .overlay(RoundedRectangle(cornerRadius: Radius.lg).stroke(Brand.Colors.border, lineWidth: 1))
  }
}
