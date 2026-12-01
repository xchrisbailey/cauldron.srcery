import Bedrock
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
            .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
      }
    }
    .padding(.horizontal, Space.s4)
    .padding(.vertical, Space.s1)
    .brandFloatingGlass(in: BrandGlassShape.notice, interactive: true)
    .accessibilityElement(children: .contain)
  }
}
