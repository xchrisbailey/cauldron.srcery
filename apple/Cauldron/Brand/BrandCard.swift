import Bedrock
import SwiftUI

extension View {
  /// A card on the page: `bgSurface` with a `border` hairline and the `md` radius, and no
  /// shadow, since only floating layers cast one.
  func brandCard(padding: CGFloat = Space.s4) -> some View {
    self
      .padding(padding)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background {
        RoundedRectangle(cornerRadius: Radius.md)
          .fill(Brand.Colors.bgSurface)
          .stroke(Brand.Colors.border, lineWidth: 1)
      }
  }
}
