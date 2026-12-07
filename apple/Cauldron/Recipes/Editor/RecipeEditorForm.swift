import Bedrock
import CauldronImports
import CauldronKit
import SwiftData
import SwiftUI

/// The editor's fields, over a draft binding.
struct RecipeEditorForm: View {
  @Binding var draft: RecipeDraft
  let recipe: RecipeRecord?
  /// The problems to show: every one once the cook has tried to save, before that only those of
  /// fields they have been to and left.
  let errors: RecipeDraft.Errors?
  /// Whether to say at the top that some fields need a fix: once Save has been tried, not
  /// before.
  var showsSummary = true
  let couldntSave: Bool
  /// Whether an estimate is being asked for, and what the last ask came to if it needs saying.
  var estimating = false
  var estimateMessage: CopyString?
  var onEstimate: () -> Void = {}
  /// Which field has the keyboard, so the editor knows when one is left.
  var focus: FocusState<RecipeDraft.Field?>.Binding?
  /// A new recipe's draft is kept: say so, and offer to start over.
  var keptNote: CopyString?
  var onStartOver: (() -> Void)?
  /// For a draft from Distill: the recipe already saved from the same link, and opening it.
  var duplicate: ImportReview.Duplicate?
  var onOpenDuplicate: () -> Void = {}
  @State private var confirmingStartOver = false

  var body: some View {
    List {
      if keptNote != nil || onStartOver != nil {
        Section {
          HStack(alignment: .firstTextBaseline) {
            if let keptNote {
              Text(verbatim: keptNote.text)
                .bedrockType(.callout)
                .foregroundStyle(Brand.Colors.textMuted)
            }
            Spacer(minLength: Space.s2)
            if let onStartOver {
              Button {
                confirmingStartOver = true
              } label: {
                Text(verbatim: Copy.editor.startOver.text)
                  .frame(minWidth: 44, minHeight: 44)
                  .contentShape(.rect)
              }
              .buttonStyle(.borderless)
              .bedrockType(.callout)
              .tint(Brand.Colors.primary)
              .confirmationDialog(
                Text(verbatim: Copy.editor.startOver.text),
                isPresented: $confirmingStartOver,
                titleVisibility: .visible
              ) {
                Button(role: .destructive, action: onStartOver) {
                  Text(verbatim: Copy.editor.startOver.text)
                }
                Button(role: .cancel) {
                } label: {
                  Text(verbatim: Copy.editor.stay.text)
                }
              } message: {
                Text(verbatim: Copy.editor.startOverConfirm.text)
              }
            }
          }
        }
        .listRowBackground(Brand.Colors.bgSurface)
      }
      if showsSummary, let errors, !errors.isEmpty {
        Section {
          Text(verbatim: Copy.editor.fixErrors.text)
            .bedrockType(.callout)
            .foregroundStyle(Brand.Colors.dangerText)
        }
        .listRowBackground(Brand.Colors.bgSurface)
      }
      if couldntSave {
        Section {
          Text(verbatim: Copy.editor.couldntSave.text)
            .bedrockType(.callout)
            .foregroundStyle(Brand.Colors.dangerText)
        }
        .listRowBackground(Brand.Colors.bgSurface)
      }

      if let imported = draft.imported {
        ImportSourceSection(
          draft: draft, imported: imported, duplicate: duplicate, onOpenDuplicate: onOpenDuplicate)
      }

      RecipePhotoSection(draft: $draft, recipe: recipe)

      Section {
        EditorField(
          label: Copy.editor.title, text: $draft.title, error: errors?[.title], focus: focus,
          field: .title, axis: .vertical,
          optional: false, flagged: draft.review.contains(.title))
        EditorField(
          label: Copy.editor.description, text: $draft.summary, error: errors?[.summary],
          focus: focus, field: .summary,
          axis: .vertical, flagged: draft.review.contains(.description))
      }
      .listRowBackground(Brand.Colors.bgSurface)

      Section {
        EditorField(
          label: Copy.editor.servings, text: $draft.servings, error: errors?[.servings],
          focus: focus, field: .servings,
          mono: true, numeric: true, flagged: draft.review.contains(.servings))
        EditorField(
          label: Copy.editor.prepMinutes, text: $draft.prepMinutes, error: errors?[.prepMinutes],
          focus: focus, field: .prepMinutes,
          mono: true, numeric: true, flagged: draft.review.contains(.prepMinutes))
        EditorField(
          label: Copy.editor.cookMinutes, text: $draft.cookMinutes, error: errors?[.cookMinutes],
          focus: focus, field: .cookMinutes,
          mono: true, numeric: true, flagged: draft.review.contains(.cookMinutes))
        EditorField(
          label: Copy.editor.totalMinutes, text: $draft.totalMinutes,
          error: errors?[.totalMinutes], focus: focus, field: .totalMinutes, mono: true,
          numeric: true,
          flagged: draft.review.contains(.totalMinutes))
      }
      .listRowBackground(Brand.Colors.bgSurface)

      RecipeMacroFieldsSection(
        draft: $draft, errors: errors, focus: focus, estimating: estimating,
        estimateMessage: estimateMessage, onEstimate: onEstimate)

      RecipeTagsSection(
        draft: $draft, error: errors?[.tags], flagged: draft.review.contains(.tags))

      Section {
        EditorField(
          label: Copy.editor.sourceUrl, text: $draft.sourceURL, error: errors?[.sourceURL],
          focus: focus, field: .sourceURL,
          url: true, flagged: draft.review.contains(.sourceUrl))
      }
      .listRowBackground(Brand.Colors.bgSurface)

      RecipeIngredientsSection(draft: $draft, recipe: recipe, errors: errors)
      RecipeStepsSection(draft: $draft, recipe: recipe, errors: errors)

      Section {
        EditorField(
          label: Copy.editor.notes, text: $draft.notes, error: errors?[.notes], focus: focus,
          field: .notes, axis: .vertical,
          flagged: draft.review.contains(.notes))
      }
      .listRowBackground(Brand.Colors.bgSurface)
    }
    // A List, not a Form: on a Mac a Form lays a field out as a value to the right of a label.
    #if os(iOS)
      .listStyle(.insetGrouped)
    #else
      .listStyle(.inset)
    #endif
    #if os(iOS)
      // Reorder handles and delete controls on the lists' rows, without an Edit button to find.
      .environment(\.editMode, .constant(.active))
    #endif
    .scrollContentBackground(.hidden)
    .background(Brand.Colors.bg)
    .foregroundStyle(Brand.Colors.text)
  }
}

/// A labelled text field with its problem, if any, under it. Quantities are set in Geist Mono.
struct EditorField: View {
  let label: CopyString
  @Binding var text: String
  var error: CopyString?
  /// Where the editor learns the field was left, with the field it stands for.
  var focus: FocusState<RecipeDraft.Field?>.Binding?
  var field: RecipeDraft.Field?
  var axis: Axis = .horizontal
  var mono = false
  /// Whole numbers.
  var numeric = false
  /// Numbers that can have a fraction, such as grams.
  var decimal = false
  var url = false
  /// Shows "Optional" in an empty field, for everything but the title.
  var optional = true
  /// An importer wasn't sure of this field: it is shown in the Tips colour until it is changed.
  var flagged = false

  var body: some View {
    VStack(alignment: .leading, spacing: Space.s1) {
      HStack(spacing: Space.s2) {
        Text(verbatim: label.text)
          .bedrockType(.callout)
          .foregroundStyle(Brand.Colors.textMuted)
        if flagged { FlagNote() }
      }
      tracked(entry)
        .textFieldStyle(.plain)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bedrockType(mono ? .code : .body)
        #if os(iOS)
          .keyboardType(numeric ? .numberPad : decimal ? .decimalPad : url ? .URL : .default)
          .textInputAutocapitalization(url ? .never : nil)
        #endif
        .autocorrectionDisabled(url || numeric || decimal)
        .accessibilityLabel(Text(verbatim: label.text))
      if let error {
        Text(verbatim: error.text)
          .bedrockType(.callout)
          .foregroundStyle(Brand.Colors.dangerText)
      }
    }
    .flagged(flagged)
  }

  private var prompt: Text? {
    optional ? Text(verbatim: Copy.editor.optional.text) : nil
  }

  /// The entry, reporting to the editor which field has the keyboard when it is told which.
  @ViewBuilder
  private func tracked(_ entry: some View) -> some View {
    if let focus, let field {
      entry.focused(focus, equals: field)
    } else {
      entry
    }
  }

  @ViewBuilder
  private var entry: some View {
    if axis == .vertical {
      TextField("", text: $text, prompt: prompt, axis: .vertical).lineLimit(1...8)
    } else {
      TextField("", text: $text, prompt: prompt)
    }
  }
}

/// "Check this", beside what an importer wasn't sure of.
struct FlagNote: View {
  var detail: CopyString?

  var body: some View {
    Text(
      verbatim: Copy.display.withLabelAndDetail(Copy.editor.needsALook.text, detail: detail?.text)
        .text
    )
    .bedrockType(.callout)
    .foregroundStyle(Brand.Colors.warningText)
  }
}

extension View {
  /// The warning wash around a field an importer wasn't sure of (`flagged` in the web editor).
  func flagged(_ on: Bool) -> some View {
    padding(on ? Space.s2 : 0)
      .background {
        RoundedRectangle(cornerRadius: Radius.md)
          .fill(on ? Brand.Colors.warningSubtle : .clear)
          .stroke(on ? Brand.Colors.warning : .clear, lineWidth: 1)
      }
  }
}
