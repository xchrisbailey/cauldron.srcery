import Bedrock
import CauldronImports
import CauldronKit
import SwiftData
import SwiftUI

/// Estimate macros for a saved recipe, in the state the recipe is in: the button, a line saying
/// the estimate is waiting, or a note that the last try gave up with the button there to ask
/// again. The line for how the AI stands sits under it when it needs attention, such as a
/// missing key, which is why an estimate is waiting.
struct RecipeEstimateControl: View {
  let recipe: RecipeRecord
  let ai: RecipeAIService
  @Environment(\.modelContext) private var context
  @Environment(\.wording) private var wording

  var body: some View {
    let state = RecipeMacroEstimates.state(of: recipe)
    VStack(alignment: .leading, spacing: Space.s2) {
      switch state {
      case .hidden:
        EmptyView()
      case .waiting:
        HStack(spacing: Space.s2) {
          ProgressView().controlSize(.small)
          Text(verbatim: Copy.editor.divining.text(wording))
            .bedrockType(.callout)
        }
        .foregroundStyle(Brand.Colors.textMuted)
        .accessibilityElement(children: .combine)
      case .idle, .failed:
        if state == .failed {
          Text(verbatim: Copy.editor.divineFailed.text)
            .bedrockType(.callout)
            .foregroundStyle(Brand.Colors.dangerText)
        }
        Button(action: estimate) {
          Label {
            Text(verbatim: Copy.editor.divineMacros.text(wording))
          } icon: {
            Image(systemName: "sparkles")
              .foregroundStyle(Brand.Colors.textMuted)
          }
        }
        .buttonStyle(RecipeActionButtonStyle(.secondary))
        // A button that fills its width would stretch across a wide window.
        .frame(maxWidth: 320)
      }
      if state != .hidden, ai.status.needsAttention {
        AIStatusLine(status: ai.status)
          .bedrockType(.callout)
          .foregroundStyle(Brand.Colors.textMuted)
      }
    }
  }

  private func estimate() {
    let context = context
    Task { await RecipeMacroEstimates.estimate(recipe, in: context, using: ai) }
  }
}
