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
        if estimating {
          HStack(spacing: Space.s2) {
            ProgressView().controlSize(.small)
            Text(verbatim: Copy.editor.divining.text(wording))
          }
        } else {
          Label {
            Text(verbatim: Copy.editor.divineMacros.text(wording))
          } icon: {
            Image(systemName: "sparkles")
              .foregroundStyle(Brand.Colors.textMuted)
          }
        }
      }
      .buttonStyle(RecipeActionButtonStyle(.secondary))
      // A button that fills its width would stretch across a wide window.
      .frame(maxWidth: 320, alignment: .leading)
      .disabled(estimating)
      if status.needsAttention {
        AIStatusLine(status: status)
          .bedrockType(.callout)
          .foregroundStyle(Brand.Colors.textMuted)
      }
    }
  }
}

#if DEBUG
  #Preview("Light") {
    VStack(alignment: .leading, spacing: Space.s4) {
      RecipeEditorEstimateRow(estimating: false, status: .ready, onEstimate: {})
      RecipeEditorEstimateRow(estimating: true, status: .ready, onEstimate: {})
      RecipeEditorEstimateRow(estimating: false, status: .missingKey, onEstimate: {})
    }
    .environment(RecipeAIService.offline())
    .padding(Space.s5)
    .background(Brand.Colors.bgSurface)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .light)
  }

  #Preview("Dark") {
    VStack(alignment: .leading, spacing: Space.s4) {
      RecipeEditorEstimateRow(estimating: false, status: .ready, onEstimate: {})
      RecipeEditorEstimateRow(estimating: true, status: .ready, onEstimate: {})
      RecipeEditorEstimateRow(estimating: false, status: .missingKey, onEstimate: {})
    }
    .environment(RecipeAIService.offline())
    .padding(Space.s5)
    .background(Brand.Colors.bgSurface)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .dark)
  }
#endif
