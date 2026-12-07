import Bedrock
import CauldronImports
import CauldronKit
import SwiftUI

/// A step's timer: the time it will count, and a control to add, change or remove it
/// (`Timer` in the web editor's `StepRows.tsx`). Once set by hand it no longer follows the
/// step's text.
struct StepTimerView: View {
  @Binding var draft: RecipeDraft
  let step: StepRowDraft
  let open: Bool
  let toggle: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: Space.s2) {
      ViewThatFits(in: .horizontal) {
        HStack(spacing: Space.s2) {
          timerSummary
          toggleButton
        }
        VStack(alignment: .leading, spacing: Space.s1) {
          timerSummary
          toggleButton
        }
      }
      if open { StepTimerFields(draft: $draft, stepID: step.id) }
    }
  }

  @ViewBuilder
  private var timerSummary: some View {
    if let seconds = step.timerSeconds {
      Label {
        Text(verbatim: formatTimer(seconds)).bedrockType(.code)
      } icon: {
        Image(systemName: "timer")
      }
      .foregroundStyle(Brand.Colors.primaryText)
    }
  }

  private var toggleButton: some View {
    Button(action: toggle) {
      Text(
        verbatim: (step.timerSeconds == nil ? Copy.editor.addTimer : Copy.editor.changeTimer)
          .text
      )
      .frame(minWidth: 44, minHeight: 44, alignment: .leading)
      .contentShape(.rect)
    }
    .buttonStyle(.borderless)
    .bedrockType(.callout)
    .tint(Brand.Colors.primary)
    .accessibilityAddTraits(open ? .isSelected : [])
  }
}

private struct StepTimerFields: View {
  @Binding var draft: RecipeDraft
  let stepID: UUID
  /// What is typed, which can be something that isn't a number yet; the timer keeps its last
  /// good value meanwhile.
  @State private var minutes: String
  @ScaledMetric(relativeTo: .body) private var fieldWidth: CGFloat = 80

  init(draft: Binding<RecipeDraft>, stepID: UUID) {
    _draft = draft
    self.stepID = stepID
    let seconds = draft.wrappedValue.steps.first { $0.id == stepID }?.timerSeconds
    _minutes = State(initialValue: stepTimerMinutesText(seconds, locale: RecipeDraft.numberLocale))
  }

  private var seconds: Int? { draft.steps.first { $0.id == stepID }?.timerSeconds }

  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: Space.s2) {
        minutesLabel
        minutesField
        clearButton
      }
      VStack(alignment: .leading, spacing: Space.s2) {
        minutesLabel
        HStack(spacing: Space.s2) {
          minutesField
          clearButton
        }
      }
    }
    .padding(Space.s2)
    .background(Brand.Colors.bgMuted, in: RoundedRectangle(cornerRadius: Radius.md))
  }

  private var minutesLabel: some View {
    Text(verbatim: Copy.editor.timerMinutes.text)
      .bedrockType(.callout)
      .foregroundStyle(Brand.Colors.textMuted)
  }

  private var minutesField: some View {
    TextField("", text: binding)
      .textFieldStyle(.plain)
      .bedrockType(.code)
      #if os(iOS)
        .keyboardType(.decimalPad)
      #endif
      .autocorrectionDisabled()
      .frame(minWidth: 44, idealWidth: fieldWidth, maxWidth: fieldWidth)
      .padding(.horizontal, Space.s2)
      .padding(.vertical, Space.s2)
      .background(Brand.Colors.bgSubtle, in: RoundedRectangle(cornerRadius: Radius.sm))
      .accessibilityLabel(Text(verbatim: Copy.editor.timerMinutes.text))
  }

  @ViewBuilder
  private var clearButton: some View {
    if seconds != nil {
      Button {
        draft.clearTimer(stepID)
        minutes = ""
      } label: {
        Text(verbatim: Copy.editor.clearTimer.text)
          .frame(minWidth: 44, minHeight: 44)
          .contentShape(.rect)
      }
      .buttonStyle(.borderless)
      .bedrockType(.callout)
      .tint(Brand.Colors.primary)
    }
  }

  private var binding: Binding<String> {
    Binding(
      get: { minutes },
      set: { text in
        minutes = text
        draft.setTimer(stepID, minutes: text)
      })
  }
}
