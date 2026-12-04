import Bedrock
import CauldronKit
import SwiftData
import SwiftUI

/// Cook mode: one step at a time in large type, with the step's ingredients and timer, and
/// Previous and Next. Timers keep running across steps, and the screen stays on. Shared by the
/// iPhone's full-screen cover and the Mac's brew window.
struct BrewScreen: View {
  @Environment(\.wording) private var wording
  let model: BrewModel
  /// The recipe, to mark it cooked when the last step is done.
  let recipe: RecipeRecord
  let onClose: () -> Void

  @Environment(\.modelContext) private var context
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.legibilityWeight) private var legibilityWeight
  @State private var couldntSave = false
  /// The editor, offered when there are no steps.
  @State private var editing = false
  @ScaledMetric(relativeTo: .title) private var stepSize: CGFloat = TypeStyle.title1.size
  /// Whether the screen is wide enough for the step and what it needs side by side.
  @State private var wide = false

  /// From this width the step's text and its ingredients and timer sit in two columns: an open
  /// foldable iPhone, an iPad, a wide Mac window. Two equal columns put the gap where a
  /// foldable's crease is, so no line of the step runs across it.
  nonisolated static let twoColumnWidth: CGFloat = 760
  static let gutter: CGFloat = Space.s12

  var body: some View {
    Group {
      if model.hasSteps {
        stepScreen
      } else {
        emptyScreen
      }
    }
    .onGeometryChange(for: Bool.self) { proxy in
      proxy.size.width >= Self.twoColumnWidth
    } action: {
      wide = $0
    }
    .background(Brand.Colors.bg)
    .foregroundStyle(Brand.Colors.text)
    .task {
      await model.begin()
      // Notice timers that ran out. The notification for each was scheduled when it started.
      while !Task.isCancelled {
        await model.timers.refresh()
        try? await Task.sleep(for: .milliseconds(250))
      }
    }
    .onDisappear { model.end() }
    // The steps this brew was planned from are the ones the recipe had when it began, so after
    // an edit the cook goes back to the recipe and starts again.
    .sheet(isPresented: $editing) {
      RecipeEditorSheet(recipe: recipe, onSaved: { _ in onClose() })
    }
  }

  private var stepScreen: some View {
    VStack(alignment: .leading, spacing: Space.s4) {
      header
      progressBar
      if twoColumns {
        HStack(alignment: .top, spacing: Self.gutter) {
          column {
            stepText
            notes
          }
          column { stepAids }
        }
      } else {
        column {
          stepText
          stepAids
          notes
        }
      }
      otherTimers
    }
    .padding(.horizontal, Space.s5)
    .padding(.top, Space.s4)
    .frame(maxWidth: wide ? 1200 : 680, maxHeight: .infinity, alignment: .top)
    .frame(maxWidth: .infinity)
    .safeAreaBar(edge: .bottom) {
      controls
        .padding(.horizontal, Space.s5)
        .padding(.vertical, Space.s2)
        .frame(maxWidth: wide ? 1200 : 680)
    }
  }

  private var emptyScreen: some View {
    VStack(alignment: .leading, spacing: Space.s4) {
      header
      ScrollView {
        VStack(spacing: Space.s4) {
          EmptyState(systemImage: "timer", message: Copy.brewing.noSteps)
          Button {
            editing = true
          } label: {
            Text(verbatim: Copy.brewing.editRecipe.text)
          }
          .buttonStyle(RecipeActionButtonStyle(.primary))
          Button(action: onClose) {
            Text(verbatim: Copy.brewing.leave.text)
          }
          .buttonStyle(RecipeActionButtonStyle())
        }
        .frame(maxWidth: .infinity)
      }
      .scrollBounceBehavior(.basedOnSize)
    }
    .padding(.horizontal, Space.s5)
    .padding(.vertical, Space.s4)
    .frame(maxWidth: wide ? 1200 : 680, maxHeight: .infinity, alignment: .top)
    .frame(maxWidth: .infinity)
  }

  // MARK: Top

  private var header: some View {
    HStack(alignment: .firstTextBaseline) {
      Button(action: onClose) {
        Image(systemName: "xmark")
          .frame(width: 32, height: 32)
          .accessibilityHidden(true)
      }
      .buttonStyle(.glass)
      .buttonBorderShape(.circle)
      .accessibilityLabel(
        Text(
          verbatim: Copy.display.leaveRecipe(
            Copy.brewing.leave.text, title: model.plan.recipe.title
          ).text)
      )
      #if os(macOS)
        .keyboardShortcut(.escape, modifiers: [])
      #endif
      Spacer()
      if model.hasSteps {
        Text(verbatim: Copy.brewing.stepOf(model.index + 1, model.plan.count).text)
          .bedrockType(.code)
          .foregroundStyle(Brand.Colors.textMuted)
      }
      Spacer()
      // Balances the close button, so the step count sits in the middle.
      Color.clear.frame(width: 44, height: 1)
    }
  }

  private var progressBar: some View {
    ProgressView(value: model.progress)
      .tint(Brand.Colors.primary)
      .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: model.index)
      .accessibilityLabel(
        Text(verbatim: Copy.brewing.stepOf(model.index + 1, model.plan.count).text))
  }

  // MARK: The step

  /// Two columns only when the step has something to put in the second.
  private var twoColumns: Bool {
    wide && (model.timerSeconds != nil || !model.plan.ingredients(for: model.index).isEmpty)
  }

  /// One scrolling column of the step.
  private func column(@ViewBuilder _ content: () -> some View) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Space.s6) {
        content()
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .scrollIndicators(.hidden)
  }

  /// The step's section and its text.
  @ViewBuilder
  private var stepText: some View {
    if let step = model.step {
      if let section = step.section, !section.isEmpty {
        Text(verbatim: section)
          .bedrockType(.code)
          .foregroundStyle(Brand.Colors.textMuted)
          .textCase(.uppercase)
      }
      Text(BrewStepText.attributed(step.text, size: stepSize, bold: legibilityWeight == .bold))
        .lineSpacing(stepSize * 0.25)
        .accessibilityLabel(
          Text(
            verbatim: Copy.display.accessibleStep(
              Copy.brewing.stepOf(model.index + 1, model.plan.count).text, text: step.text
            ).text))
    }
  }

  /// What the step needs: its ingredients and its timer.
  @ViewBuilder
  private var stepAids: some View {
    if model.step != nil {
      let ingredients = model.plan.ingredients(for: model.index)
      if !ingredients.isEmpty {
        VStack(alignment: .leading, spacing: Space.s2) {
          Text(verbatim: Copy.brewing.forThisStep.text)
            .bedrockType(.caption)
            .foregroundStyle(Brand.Colors.textMuted)
            .accessibilityAddTraits(.isHeader)
          ForEach(ingredients.enumerated(), id: \.offset) { _, line in
            IngredientLineView(line: line)
          }
        }
        .brandCard()
      }
      if let seconds = model.timerSeconds {
        BrewTimerRing(model: model, seconds: seconds)
          .frame(maxWidth: .infinity)
          .brandCard()
      }
    }
  }

  private var otherTimers: some View {
    let timers = model.otherTimers
    return Group {
      if !timers.isEmpty {
        ScrollView(.horizontal) {
          HStack(spacing: Space.s2) {
            ForEach(timers, id: \.step) { timer in
              Button {
                model.go(to: timer.step)
              } label: {
                TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                  HStack(spacing: Space.s2) {
                    Text(verbatim: Copy.brewing.timerFor(timer.step + 1).text)
                    Text(
                      verbatim: timer.state == .done
                        ? Copy.brewing.timeUp.text
                        : BrewClock.text(model.timers.remaining(of: timer.step))
                    )
                    .bedrockType(.code)
                  }
                  .bedrockType(.callout)
                  .foregroundStyle(
                    timer.state == .done ? Brand.Colors.dangerText : Brand.Colors.text
                  )
                  .padding(.horizontal, Space.s3)
                  .frame(minHeight: 44)
                  .background(
                    timer.state == .done ? Brand.Colors.dangerSubtle : Brand.Colors.bgSubtle,
                    in: Capsule())
                }
              }
              .buttonStyle(.plain)
              .accessibilityInputLabels([Text(verbatim: Copy.brewing.timerFor(timer.step + 1).text)]
              )
            }
          }
        }
        .scrollIndicators(.hidden)
        .accessibilityLabel(Text(verbatim: Copy.brewing.timers.text))
      }
    }
  }

  // MARK: Controls

  /// Previous and Next in one Liquid Glass bar at the bottom, blending as one shape. The way
  /// forward is the tinted one unless the timer's Start or Resume leads.
  private var controls: some View {
    GlassEffectContainer(spacing: Space.s2) {
      // Side by side where they fit; stacked, with the way forward first, where they don't.
      ViewThatFits(in: .horizontal) {
        HStack(spacing: Space.s2) {
          previousButton
          forwardButtons
        }
        VStack(spacing: Space.s2) {
          forwardButtons
          previousButton
        }
      }
    }
    .controlSize(.large)
  }

  /// What the screen has to say under the step: a save that failed, refused notifications, and
  /// the reminder that the screen stays on (or, on the Mac, the keys).
  private var notes: some View {
    VStack(spacing: Space.s2) {
      if couldntSave {
        Text(verbatim: Copy.errors.internal.text)
          .bedrockType(.callout)
          .foregroundStyle(Brand.Colors.dangerText)
      }
      if model.timers.notificationsRefused && !model.timers.board.timers.isEmpty {
        Text(verbatim: Copy.brewMode.notificationsRefused.text)
          .bedrockType(.callout)
          .foregroundStyle(Brand.Colors.dangerText)
      }
      #if os(iOS)
        Text(verbatim: Copy.brewing.wakeOn.text)
          .bedrockType(.callout)
          .foregroundStyle(Brand.Colors.textMuted)
      #else
        Text(verbatim: Copy.brewing.keys.text)
          .bedrockType(.callout)
          .foregroundStyle(Brand.Colors.textMuted)
      #endif
    }
  }

  private var previousButton: some View {
    Button {
      model.previous()
    } label: {
      Text(verbatim: Copy.brewing.previousStep.text).frame(maxWidth: .infinity)
    }
    .buttonStyle(.glass)
    .disabled(!model.canGoBack)
    .keyboardShortcut(.leftArrow, modifiers: [])
  }

  /// Next step; on the last step, Brewed.
  @ViewBuilder
  private var forwardButtons: some View {
    if model.isLast {
      Button {
        Task { await finish() }
      } label: {
        Text(verbatim: Copy.brewing.brewed.text(wording)).frame(maxWidth: .infinity)
      }
      .buttonStyle(ForwardStepButtonStyle(prominent: model.leadingButton == .step))
    } else {
      Button {
        model.next()
      } label: {
        Text(verbatim: Copy.brewing.nextStep.text).frame(maxWidth: .infinity)
      }
      .buttonStyle(ForwardStepButtonStyle(prominent: model.leadingButton == .step))
      .keyboardShortcut(.rightArrow, modifiers: [])
    }
  }

  private func finish() async {
    couldntSave = false
    do {
      let finished = try await model.finish {
        guard let today = RecipeCooking.today() else { throw RecipeCooking.NoDay() }
        try RecipeCooking.markCooked(recipe, on: today, context: context)
      }
      if finished { onClose() }
    } catch {
      couldntSave = true
    }
  }
}

/// Next step or Done cooking in tinted glass when it leads, and plain glass when the timer
/// leads. Parameterized in one style so flipping `leadingButton` keeps VoiceOver focus.
private struct ForwardStepButtonStyle: PrimitiveButtonStyle {
  let prominent: Bool

  func makeBody(configuration: Configuration) -> some View {
    if prominent {
      Button(role: configuration.role, action: configuration.trigger) {
        configuration.label.foregroundStyle(Brand.Colors.onPrimary)
      }
      .buttonStyle(.glassProminent)
      .tint(Brand.Colors.primary)
    } else {
      Button(role: configuration.role, action: configuration.trigger) {
        configuration.label
      }
      .buttonStyle(.glass)
    }
  }
}

/// The timer on a step: a ring that empties, the time left, and Start, Pause, Resume or Reset,
/// and a minute more. It reads the clock itself, so it is right whenever it is drawn.
struct BrewTimerRing: View {
  let model: BrewModel
  let seconds: Int
  @ScaledMetric(relativeTo: .largeTitle) private var ringSize: CGFloat = 190

  var body: some View {
    let size = min(ringSize, 260)
    VStack(spacing: Space.s3) {
      TimelineView(.periodic(from: .now, by: 0.25)) { _ in
        let timer = model.timers.timer(for: model.index)
        let left = timer == nil ? seconds : model.timers.remaining(of: model.index)
        let total = max(1, timer?.totalSeconds ?? seconds)
        let done = timer?.state == .done
        let paused = if case .paused = timer?.state { true } else { false }
        ZStack {
          Circle().stroke(Brand.Colors.bgMuted, lineWidth: 8)
          Circle()
            .trim(from: 0, to: done ? 0 : CGFloat(left) / CGFloat(total))
            .stroke(
              Brand.Colors.primary,
              style: StrokeStyle(lineWidth: 8, lineCap: .round)
            )
            .rotationEffect(.degrees(-90))
          Text(verbatim: done ? Copy.brewing.timeUp.text : BrewClock.text(left))
            .brandTimerFace(compact: done)
            .foregroundStyle(done ? Brand.Colors.dangerText : Brand.Colors.text)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, Space.s4)
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: Copy.brewing.timers.text))
        .accessibilityValue(
          Text(
            verbatim: done
              ? Copy.brewing.timeUp.text
              : paused
                ? Copy.display.commaSeparated(BrewClock.text(left), Copy.brewMode.paused.text).text
                : BrewClock.text(left)))
      }
      ViewThatFits(in: .horizontal) {
        HStack(spacing: Space.s2) {
          timerButtons
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
        }
        VStack(spacing: Space.s2) {
          timerButtons
        }
      }
    }
  }

  @ViewBuilder
  private var timerButtons: some View {
    if let action = model.timerAction {
      Button {
        Task { await model.toggleTimer() }
      } label: {
        Text(verbatim: Self.label(action))
      }
      .buttonStyle(
        RecipeActionButtonStyle(model.leadingButton == .timer ? .primary : .secondary)
      )
      .keyboardShortcut(.space, modifiers: [])
    }
    if let timer = model.timers.timer(for: model.index), timer.state != .done {
      Button {
        Task { await model.addMinute() }
      } label: {
        Text(verbatim: Copy.brewMode.addMinute.text)
      }
      .buttonStyle(RecipeActionButtonStyle())
      Button {
        Task { await model.resetTimer() }
      } label: {
        Text(verbatim: Copy.brewing.reset.text)
      }
      .buttonStyle(RecipeActionButtonStyle())
    }
  }

  static func label(_ action: BrewModel.TimerAction) -> String {
    switch action {
    case .start: Copy.brewing.startTimer.text
    case .pause: Copy.brewing.pause.text
    case .resume: Copy.brewing.resume.text
    case .reset: Copy.brewing.reset.text
    }
  }
}

extension RecipeCooking {
  /// There was no calendar day for now, which doesn't happen.
  struct NoDay: Error {}
}

/// A step's text, with its quantities, temperatures and times in Geist Mono.
enum BrewStepText {
  static func attributed(_ text: String, size: CGFloat, bold: Bool = false) -> AttributedString {
    var result = AttributedString(text)
    // title1's size at title2's semibold weight, stepping up when Bold Text is enabled.
    let bodyWeight: Font.Weight = bold ? .bold : TypeStyle.title2.weight
    let measureWeight: Font.Weight = bold ? .semibold : TypeStyle.code.weight
    result.font = Font(
      Brand.Fonts.ctFont(.ui, size: size, weight: Brand.Fonts.weightValue(bodyWeight)))
    for range in StepMeasures.ranges(in: text) {
      if let lower = AttributedString.Index(range.lowerBound, within: result),
        let upper = AttributedString.Index(range.upperBound, within: result)
      {
        result[lower..<upper].font = Font(
          Brand.Fonts.ctFont(
            .mono, size: size * 0.92, weight: Brand.Fonts.weightValue(measureWeight)))
      }
    }
    return result
  }
}
