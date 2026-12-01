import Bedrock
import CauldronImports
import CauldronKit
import SwiftUI

/// The share sheet, variant B ("Summary", #195): reading with Cancel; one screen of what was
/// found with Save and the ways out; a plain notice when it couldn't read; and the two
/// confirmations. All the logic is `ShareSheetModel`; this only draws it.
struct ShareSheetView: View {
  /// The Mac share popover's size (#205). It is fixed: the popover doesn't grow with its content.
  /// The ready state scrolls inside it with Save pinned under; every other state fits as it is.
  static let popoverSize = CGSize(width: 380, height: 520)

  let model: ShareSheetModel
  /// Starts with the folded sections open; for the view checks.
  var unfolded = false

  var body: some View {
    Group {
      switch model.phase {
      case .reading: reading
      case .ready(let review):
        VStack(spacing: 0) {
          if let failure = model.retainedFailure {
            Text(verbatim: failure.message.text).foregroundStyle(Brand.Colors.dangerText).padding()
          }
          ReadySummary(review: review, model: model, unfolded: unfolded)
        }
      case .saved:
        ShareConfirmation(
          outcome: .sent(
            title: Copy.importNative.savedToRecipes.text,
            detail: Copy.importNative.savedDetail.text))
      case .sent:
        VStack(spacing: 0) {
          ShareConfirmation(
            outcome: .sent(
              title: Copy.sharedOpening.kept.text,
              detail: model.continuationDetail.text))
          #if os(macOS)
            if model.isOpening { ProgressView().padding(.bottom, Space.s6) }
          #endif
          if model.openingResult == .failed {
            Button(Copy.editor.done.text) { model.finishManualContinuation() }
              .buttonStyle(ShareButtonStyle(kind: .prominent))
              .padding(.bottom, Space.s6)
          }
        }
      case .failed(let notice): failed(notice)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Brand.Colors.bg.ignoresSafeArea())
    .tint(Brand.Colors.primary)
    .task { model.start() }
  }

  private var continuationLabel: CopyString {
    #if os(iOS)
      Copy.sharedDrafts.continueInCauldron
    #else
      Copy.importNative.editInCauldron
    #endif
  }

  private var continuationGuidance: CopyString {
    #if os(iOS)
      Copy.sharedDrafts.openToFinish
    #else
      Copy.sharedOpening.macContinuation
    #endif
  }

  private var reading: some View {
    VStack(spacing: Space.s4) {
      ProgressView().tint(Brand.Colors.primary)
      Text(verbatim: Copy.importNative.readingRecipe.text)
        .bedrockType(.body)
        .foregroundStyle(Brand.Colors.textMuted)
      Button(Copy.recipeView.cancel.text) { model.cancel() }
        .buttonStyle(ShareButtonStyle(kind: .plain))
    }
    .frame(maxWidth: 360)
    .padding(Space.s6)
  }

  private func failed(_ notice: ShareSheetModel.Notice) -> some View {
    VStack(spacing: Space.s4) {
      Image(systemName: notice.kind == .noKey ? "key" : "exclamationmark.circle")
        .font(.largeTitle.weight(.light)).imageScale(.large)
        .foregroundStyle(notice.kind == .noKey ? Brand.Colors.warning : Brand.Colors.danger)
        .accessibilityHidden(true)
      Text(verbatim: notice.message.text)
        .bedrockType(.body)
        .foregroundStyle(Brand.Colors.text)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
      VStack(spacing: Space.s2) {
        if notice.canSend {
          Button(continuationLabel.text) { model.sendToCauldron() }
            .buttonStyle(ShareButtonStyle(kind: .prominent))
          Text(verbatim: continuationGuidance.text)
            .bedrockType(.caption)
            .foregroundStyle(Brand.Colors.textMuted)
            .multilineTextAlignment(.center)
        }
        Button(Copy.recipeView.cancel.text) { model.cancel() }
          .buttonStyle(ShareButtonStyle(kind: notice.canSend ? .plain : .prominent))
      }
    }
    .frame(maxWidth: 360)
    .padding(Space.s6)
  }
}

// MARK: - The ready state

/// What was found, in the order the cook reads it: the recipe, its numbers, anything to check,
/// the folded lists; and Save with the ways out pinned under them so they stay in reach.
private struct ReadySummary: View {
  let review: ShareSheetModel.Review
  let model: ShareSheetModel
  @State private var ingredientsOpen: Bool
  @State private var stepsOpen: Bool
  @State private var validationRequest = 0
  @FocusState private var focus: RecipeDraft.Field?
  @AccessibilityFocusState private var accessibilityFocus: RecipeDraft.Field?

  init(review: ShareSheetModel.Review, model: ShareSheetModel, unfolded: Bool) {
    self.review = review
    self.model = model
    _ingredientsOpen = State(initialValue: unfolded)
    _stepsOpen = State(initialValue: unfolded)
  }

  var body: some View {
    VStack(spacing: 0) {
      ScrollViewReader { proxy in
        ScrollView {
          VStack(alignment: .leading, spacing: Space.s4) {
            header
            ShareSheetFields(model: model, focus: $focus, accessibilityFocus: $accessibilityFocus)
            ForEach(Array(readOnlyProblems.enumerated()), id: \.offset) { _, problem in
              note(problem.text, "exclamationmark.circle")
            }
            StatsStrip(review: review)
            duplicateBannerSlot
            if review.linesToCheck > 0 {
              note(
                Copy.importNative.linesToCheck(review.linesToCheck).text, "exclamationmark.circle")
            }
            if review.rough {
              note(Copy.importNative.rough.text, "wand.and.stars")
            }
            Text(verbatim: Copy.shareSheetFields.readOnlyLists.text)
              .bedrockType(.caption)
              .foregroundStyle(Brand.Colors.textMuted)
            DisclosureGroup(isExpanded: $ingredientsOpen) {
              IngredientList(draft: review.draft).padding(.top, Space.s2)
            } label: {
              sectionTitle(Copy.importNative.ingredientsSection.text)
            }
            DisclosureGroup(isExpanded: $stepsOpen) {
              StepList(draft: review.draft).padding(.top, Space.s2)
            } label: {
              sectionTitle(Copy.importNative.stepsSection.text)
            }
          }
          .padding(Space.s4)
          .frame(maxWidth: 520, alignment: .leading)
          .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: focus) { old, new in
          if let old {
            model.blurred(old)
            if let error = model.error(for: old) {
              AccessibilityNotification.Announcement(error.text).post()
            }
          }
          if let new { withAnimation { proxy.scrollTo(new, anchor: .center) } }
        }
        .onChange(of: validationRequest) {
          if let field = model.firstInvalidField {
            withAnimation { proxy.scrollTo(field, anchor: .center) }
          }
        }
        .onAppear {
          if model.currentDraft?.trimmed(review.draft.title).isEmpty == true { focus = .title }
        }
      }
      actions
    }
  }

  /// Read-only problems use the same messages as the full editor, with the affected section.
  private var readOnlyProblems: [CopyString] {
    guard model.saveAttempted else { return [] }
    return model.readOnlyProblems
  }

  private var header: some View {
    HStack(alignment: .top, spacing: Space.s3) {
      thumbnailSlot
      VStack(alignment: .leading, spacing: Space.s1) {
        if let source = review.source {
          Text(verbatim: source)
            .bedrockType(.caption)
            .foregroundStyle(Brand.Colors.textMuted)
        }
      }
      Spacer(minLength: 0)
    }
    .accessibilityElement(children: .combine)
  }

  /// The imported cover stays with the source context above the corrections.
  @ViewBuilder private var thumbnailSlot: some View {
    if let cover = PhotoProcessing.thumbnail(of: review.thumbnail?.data, maxPixel: 240) {
      Image(decorative: cover, scale: 1)
        .resizable()
        .scaledToFill()
        .frame(width: 72, height: 72)
        .clipShape(.rect(cornerRadius: Radius.md))
    }
  }

  /// "You already have this one", when a recipe from the same link is in the box (#204).
  /// Saving still works.
  @ViewBuilder private var duplicateBannerSlot: some View {
    if review.duplicate {
      Label {
        Text(verbatim: Copy.importNative.alreadyInBox.text)
      } icon: {
        Image(systemName: "square.on.square")
      }
      .bedrockType(.caption)
      .foregroundStyle(Brand.Colors.warningText)
      .padding(Space.s2)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Brand.Colors.bgSubtle, in: .rect(cornerRadius: Radius.md))
    }
  }

  private func note(_ text: String, _ symbol: String) -> some View {
    Label {
      Text(verbatim: text).fixedSize(horizontal: false, vertical: true)
    } icon: {
      Image(systemName: symbol)
    }
    .bedrockType(.caption)
    .foregroundStyle(Brand.Colors.warningText)
  }

  private func sectionTitle(_ text: String) -> some View {
    Text(verbatim: text)
      .bedrockType(.title3)
      .foregroundStyle(Brand.Colors.text)
  }

  private var saveLabel: CopyString {
    review.duplicate ? Copy.importNative.saveAnotherCopy : Copy.importNative.saveToRecipes
  }

  private var actions: some View {
    VStack(spacing: Space.s1) {
      if model.saveAttempted && model.hasReadOnlyErrors {
        Text(verbatim: Copy.shareSheetFields.readOnlyProblems.text)
          .bedrockType(.caption)
          .foregroundStyle(Brand.Colors.dangerText)
          .fixedSize(horizontal: false, vertical: true)
      }
      Button(saveLabel.text) {
        model.save()
        if case .ready = model.phase {
          validationRequest += 1
          if let field = model.firstInvalidField {
            focus = field
            accessibilityFocus = field
            if let error = model.error(for: field) {
              AccessibilityNotification.Announcement(error.text).post()
            }
          } else if model.hasReadOnlyErrors {
            AccessibilityNotification.Announcement(Copy.shareSheetFields.readOnlyProblems.text)
              .post()
          }
        }
      }
      .buttonStyle(ShareButtonStyle(kind: .prominent))
      ViewThatFits(in: .horizontal) {
        HStack {
          Button(Copy.recipeView.cancel.text) { model.cancel() }
          Button(review.editLabel.text) { model.sendToCauldron() }
        }
        VStack(spacing: 0) {
          Button(review.editLabel.text) { model.sendToCauldron() }
          Button(Copy.recipeView.cancel.text) { model.cancel() }
        }
      }
      .buttonStyle(ShareButtonStyle(kind: .plain))
    }
    .padding(.horizontal, Space.s4)
    .padding(.vertical, Space.s2)
    .frame(maxWidth: .infinity)
    .background(Brand.Colors.bgSurface)
  }
}

/// Ingredients, steps, total time and servings, set in Geist Mono.
private struct StatsStrip: View {
  let review: ShareSheetModel.Review
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    LazyVGrid(
      columns: Array(repeating: GridItem(.flexible()), count: typeSize.isAccessibilitySize ? 2 : 4),
      spacing: Space.s2
    ) {
      stat("\(review.ingredients)", Copy.importNative.ingredientsLabel.text)
      stat("\(review.steps)", Copy.importNative.stepsLabel.text)
      stat(
        review.minutes.flatMap { $0 > 0 ? formatTimer($0 * 60) : nil }
          ?? Copy.importNative.unknownStat.text,
        Copy.recipeView.total.text)
      stat(
        review.servings.map(String.init) ?? Copy.importNative.unknownStat.text,
        Copy.importNative.servesLabel.text)
    }
    .padding(.vertical, Space.s2)
    .background(Brand.Colors.bgSurface, in: .rect(cornerRadius: Radius.md))
  }

  private func stat(_ value: String, _ label: String) -> some View {
    VStack(spacing: Space.s1) {
      Text(verbatim: value)
        .bedrockType(.code)
        .foregroundStyle(Brand.Colors.text)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
      Text(verbatim: label)
        .bedrockType(.caption)
        .foregroundStyle(Brand.Colors.textMuted)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity)
    .accessibilityElement(children: .combine)
  }
}

/// The ingredient lines as the importer read them; ones it wasn't sure of in `warningText`.
private struct IngredientList: View {
  let draft: RecipeDraft

  var body: some View {
    VStack(alignment: .leading, spacing: Space.s2) {
      ForEach(draft.ingredients.filter { !$0.isBlank }) { row in
        if row.isHeading {
          Text(verbatim: row.text)
            .bedrockType(.title3)
            .foregroundStyle(Brand.Colors.textMuted)
            .padding(.top, Space.s1)
        } else {
          line(row)
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func line(_ row: IngredientRowDraft) -> some View {
    let colour = row.flagged ? Brand.Colors.warningText : Brand.Colors.text
    return HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
      if let parsed = row.parsed {
        if let quantity = parsed.quantity {
          let measure = measureParts(quantity, unit: parsed.unit)
          Text(verbatim: measure.amount)
            .bedrockType(.code)
            .foregroundStyle(colour)
          if let unit = measure.unit {
            Text(verbatim: unit)
              .bedrockType(.code)
              .foregroundStyle(Brand.Colors.textMuted)
          }
        }
        Text(verbatim: Copy.display.commaSeparated(parsed.item, parsed.note).text)
          .bedrockType(.body)
          .foregroundStyle(colour)
      } else {
        Text(verbatim: row.text)
          .bedrockType(.body)
          .foregroundStyle(colour)
      }
      if row.flagged {
        // Not by colour alone.
        Image(systemName: "exclamationmark.circle")
          .imageScale(.small)
          .foregroundStyle(Brand.Colors.warningText)
          .accessibilityHidden(true)
      }
    }
  }
}

/// The steps, numbered.
private struct StepList: View {
  let draft: RecipeDraft

  var body: some View {
    let steps = draft.steps.filter { !$0.isBlank }
    VStack(alignment: .leading, spacing: Space.s3) {
      ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
        HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
          Text(verbatim: Copy.display.number(index + 1).text)
            .bedrockType(.code)
            .foregroundStyle(Brand.Colors.primary)
            .frame(minWidth: 18, alignment: .trailing)
          Text(verbatim: step.text)
            .bedrockType(.body)
            .foregroundStyle(step.flagged ? Brand.Colors.warningText : Brand.Colors.text)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// The sheet's two kinds of button, in the brand colours (the app's own styles are not in the
/// extension).
private struct ShareButtonStyle: ButtonStyle {
  enum Kind { case prominent, plain }
  let kind: Kind
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .bedrockType(.callout)
      .multilineTextAlignment(.center)
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, minHeight: 44)
      .foregroundStyle(kind == .prominent ? Brand.Colors.onPrimary : Brand.Colors.primaryText)
      .background(kind == .prominent ? Brand.Colors.primary : .clear, in: Capsule())
      .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
      .contentShape(Capsule())
  }
}
