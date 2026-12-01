import Bedrock
import SwiftUI

/// A short-lived line at the bottom of the library: what just happened, and Undo when it can
/// be taken back.
struct RecipeNoticeBanner: View {
  @Environment(\.wording) private var wording
  let notice: RecipeNotice
  let onUndo: () -> Void

  var body: some View {
    HStack(spacing: 12) {
      Text(verbatim: notice.text(wording))
        .bedrockType(.body)
        .lineLimit(2)
      if let undo = notice.undoLabel {
        Button(action: onUndo) {
          Text(verbatim: undo)
            .bedrockType(.callout)
            .foregroundStyle(Brand.Colors.primary)
            .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
      }
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 4)
    .brandFloatingGlass(in: BrandGlassShape.notice, interactive: true)
    .accessibilityElement(children: .contain)
  }
}
