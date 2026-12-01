import Bedrock
import SwiftUI

extension View {
  /// The page under a sheet's content. On iPhone the sheet's own Liquid Glass shows through at a
  /// partial height, so nothing is drawn; the Mac's sheet is a window, which sits on `bg`.
  func sheetCanvas() -> some View {
    #if os(iOS)
      self
    #else
      background(Brand.Colors.bg)
    #endif
  }
}
