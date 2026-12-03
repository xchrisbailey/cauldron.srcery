import Bedrock
import CauldronKit
import SwiftUI

/// A short-lived line at the bottom of the library: what just happened, and Undo when it can
/// be taken back.
struct RecipeNoticeBanner: View {
  @Environment(\.wording) private var wording
  let notice: RecipeNotice
  let onUndo: () -> Void

  var body: some View {
    HStack(spacing: Space.s3) {
      Text(verbatim: notice.text(wording))
        .bedrockType(.body)
        .lineLimit(2)
      if let undo = notice.undoLabel {
        Button(action: onUndo) {
          Text(verbatim: undo)
            .bedrockType(.callout)
            .foregroundStyle(Brand.Colors.primaryText)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
      }
    }
    .padding(.horizontal, Space.s4)
    .padding(.vertical, Space.s1)
    .brandFloatingGlass(in: BrandGlassShape.notice, interactive: notice.undoLabel != nil)
    .accessibilityElement(children: .contain)
  }
}
