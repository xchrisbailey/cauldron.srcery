import Bedrock
import CauldronImports
import CauldronKit
import SwiftUI

/// The editor's per-serving macros: Estimate macros, then four numbers in Geist Mono. What the
/// cook types here is saved as their own (`.manual`), an estimate left as it came is saved as
/// one, and fields left as they opened leave the recipe's numbers alone.
struct RecipeMacroFieldsSection: View {
  @Binding var draft: RecipeDraft
  let errors: RecipeDraft.Errors?
  var focus: FocusState<RecipeDraft.Field?>.Binding?
  /// Whether an estimate is being asked for, and what the last ask came to if it needs saying.
  var estimating = false
  var estimateMessage: CopyString?
  var onEstimate: () -> Void = {}
  @Environment(RecipeAIService.self) private var ai: RecipeAIService?
  @Environment(\.wording) private var wording

  var body: some View {
    let flagged = draft.review.contains(.macros)
    let labels = Copy.editor.macroFields
    Section {
      // Hidden where there is no AI service.
      if let ai {
        RecipeEditorEstimateRow(estimating: estimating, status: ai.status, onEstimate: onEstimate)
      }
      EditorField(
        label: labels.calories, text: $draft.calories, error: errors?[.calories], focus: focus,
        field: .calories, mono: true, numeric: true, flagged: flagged)
      EditorField(
        label: labels.protein, text: $draft.protein, error: errors?[.protein], focus: focus,
        field: .protein, mono: true, decimal: true, flagged: flagged)
      EditorField(
        label: labels.carbs, text: $draft.carbs, error: errors?[.carbs], focus: focus,
        field: .carbs, mono: true, decimal: true, flagged: flagged)
      EditorField(
        label: labels.fat, text: $draft.fat, error: errors?[.fat], focus: focus, field: .fat,
        mono: true, decimal: true, flagged: flagged)
    } header: {
      Text(verbatim: Copy.editor.macros.text)
    } footer: {
      footer.fixedSize(horizontal: false, vertical: true)
    }
    .listRowBackground(Brand.Colors.bgSurface)
  }

  /// Under the fields: a problem with the last ask, or that the numbers are an estimate to
  /// check, or that one is waiting for Save, or the usual hint.
  private var footer: Text {
    let typed = draft.typedMacros
    if let estimateMessage {
      return Text(verbatim: estimateMessage.text).foregroundStyle(Brand.Colors.dangerText)
    } else if draft.estimateOnSave && typed == .none {
      return Text(verbatim: Copy.recipeEditor.divineQueued.text)
    } else if typed != .none && typed == draft.estimatedMacros {
      return Text(verbatim: Copy.editor.divined.text(wording))
    } else {
      return Text(verbatim: Copy.editor.macrosHint.text(wording))
    }
  }
}
