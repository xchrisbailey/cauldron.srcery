import Bedrock
import CauldronKit
import SwiftUI

/// Arranges the app icon tiles in a fixed number of equal-width columns.
struct AppIconGrid: View {
  let columnCount: Int
  let selectedIcon: AppIcon
  let onSelect: (AppIcon) -> Void

  var body: some View {
    if columnCount == 4 {
      HStack(alignment: .top, spacing: Space.s2) {
        tiles(minWidth: 72)
      }
    } else {
      LazyVGrid(
        columns: Array(
          repeating: GridItem(.flexible(), spacing: Space.s3, alignment: .top),
          count: columnCount
        ),
        spacing: Space.s3
      ) {
        tiles(minWidth: nil)
      }
    }
  }

  private func tiles(minWidth: CGFloat?) -> some View {
    ForEach(AppIcon.allCases) { icon in
      AppIconTile(icon: icon, isSelected: selectedIcon == icon) {
        onSelect(icon)
      }
      .frame(minWidth: minWidth, maxWidth: .infinity)
    }
  }
}
