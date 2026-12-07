import Bedrock
import CauldronImports
import CauldronKit
import SwiftUI

/// The editor's per-serving macros: four numbers in Geist Mono. What the cook types here is
/// saved as their own (`.manual`); fields left as they opened leave the recipe's numbers alone.
struct RecipeMacroFieldsSection: View {
  @Binding var draft: RecipeDraft
  let errors: RecipeDraft.Errors?
  var focus: FocusState<RecipeDraft.Field?>.Binding?
  @Environment(\.wording) private var wording

  var body: some View {
    let flagged = draft.review.contains(.macros)
    let labels = Copy.editor.macroFields
    Section {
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
      Text(verbatim: Copy.editor.macrosHint.text(wording))
        .fixedSize(horizontal: false, vertical: true)
    }
    .listRowBackground(Brand.Colors.bgSurface)
  }
}
