import Bedrock
import CauldronImports
import CauldronKit
import SwiftUI

/// Estimate macros in the editor, and how the AI stands when it needs attention (a missing key
/// is why an estimate would wait for Save).
struct RecipeEditorEstimateRow: View {
  let estimating: Bool
  let status: RecipeAIStatus
  let onEstimate: () -> Void
  @Environment(\.wording) private var wording

  var body: some View {
    VStack(alignment: .leading, spacing: Space.s2) {
      Button(action: onEstimate) {
        HStack(spacing: Space.s2) {
          if estimating { ProgressView().controlSize(.small) }
          Text(
            verbatim: (estimating ? Copy.editor.divining : Copy.editor.divineMacros).text(wording))
        }
        .frame(minHeight: 44)
        .contentShape(.rect)
      }
      .buttonStyle(.borderless)
      .bedrockType(.callout)
      .tint(Brand.Colors.primary)
      .disabled(estimating)
      if status.needsAttention {
        AIStatusLine(status: status)
          .bedrockType(.callout)
          .foregroundStyle(Brand.Colors.textMuted)
      }
    }
  }
}
