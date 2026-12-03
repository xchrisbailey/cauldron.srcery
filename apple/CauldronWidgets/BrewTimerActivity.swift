#if os(iOS)
  import ActivityKit
  import Bedrock
  import CauldronKit
  import SwiftUI
  import WidgetKit

  /// The Lock Screen and Dynamic Island views for a step timer. They only draw what the app put
  /// in `BrewTimerAttributes`: the countdown is the system's own `Text(timerInterval:)`, which
  /// keeps counting with the app suspended. Colours are Bedrock's, through `Brand.Colors`; Geist
  /// is bundled only in the app, so the extension uses Bedrock's system font set, with the
  /// countdown in its monospaced face.
  struct BrewTimerActivity: Widget {
    var body: some WidgetConfiguration {
      ActivityConfiguration(for: BrewTimerAttributes.self) { context in
        BrewTimerLockScreen(attributes: context.attributes, state: context.state)
          .padding(Space.s4)
          .foregroundStyle(Brand.Colors.text)
          .activityBackgroundTint(Brand.Colors.bgSurface)
          .activitySystemActionForegroundColor(Brand.Colors.primary)
      } dynamicIsland: { context in
        DynamicIsland {
          DynamicIslandExpandedRegion(.leading) {
            BrewTimerTitle(attributes: context.attributes)
          }
          DynamicIslandExpandedRegion(.trailing) {
            BrewTimerCountdown(state: context.state)
              .bedrockType(.title2.numeric)
              .lineLimit(1)
              .minimumScaleFactor(0.7)
          }
          DynamicIslandExpandedRegion(.bottom) {
            BrewTimerProgress(attributes: context.attributes, state: context.state)
          }
        } compactLeading: {
          BrewTimerStatusIcon(state: context.state)
            .accessibilityLabel(Text(verbatim: context.attributes.label))
        } compactTrailing: {
          if context.state.finished {
            Image(systemName: "bell.fill")
              .foregroundStyle(Brand.Colors.dangerText)
              .accessibilityLabel(Text(verbatim: Copy.brewing.timeUp.text))
          } else {
            BrewTimerCountdown(state: context.state, showPauseIcon: false)
              .bedrockType(.caption.numeric)
              .lineLimit(1)
              .minimumScaleFactor(0.6)
              .frame(maxWidth: 52)
          }
        } minimal: {
          BrewTimerStatusIcon(state: context.state)
            .accessibilityLabel(
              Text(
                verbatim: BrewTimerAccessibility.minimalLabel(
                  attributes: context.attributes, state: context.state)))
        }
      }
    }
  }

  private struct BrewTimerStatusIcon: View {
    let state: BrewTimerAttributes.ContentState

    var body: some View {
      if state.finished {
        Image(systemName: "bell.fill")
          .foregroundStyle(Brand.Colors.dangerText)
      } else if state.endsAt == nil {
        Image(systemName: "pause.fill")
          .foregroundStyle(Brand.Colors.textMuted)
      } else {
        Image(systemName: "timer")
          .foregroundStyle(Brand.Colors.primary)
      }
    }
  }

  private enum BrewTimerAccessibility {
    static func minimalLabel(
      attributes: BrewTimerAttributes, state: BrewTimerAttributes.ContentState
    ) -> String {
      if state.finished {
        return Copy.brewing.timerDone(attributes.recipeTitle, attributes.stepNumber).text
      }
      if state.endsAt == nil {
        return Copy.display.withLabelAndDetail(attributes.label, detail: Copy.brewMode.paused.text)
          .text
      }
      return Copy.display.withLabelAndDetail(attributes.recipeTitle, detail: attributes.label).text
    }
  }

  private struct BrewTimerLockScreen: View {
    let attributes: BrewTimerAttributes
    let state: BrewTimerAttributes.ContentState
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
      VStack(alignment: .leading, spacing: Space.s3) {
        if dynamicTypeSize.isAccessibilitySize {
          VStack(alignment: .leading, spacing: Space.s2) {
            BrewTimerTitle(attributes: attributes)
            countdown
          }
        } else {
          ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
              BrewTimerTitle(attributes: attributes)
              Spacer()
              countdown
            }
            VStack(alignment: .leading, spacing: Space.s2) {
              BrewTimerTitle(attributes: attributes)
              countdown
            }
          }
        }
        BrewTimerProgress(attributes: attributes, state: state)
      }
    }

    private var countdown: some View {
      BrewTimerCountdown(state: state)
        .bedrockType(.display.numeric)
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }
  }

  /// The recipe and the step, over the timer.
  private struct BrewTimerTitle: View {
    let attributes: BrewTimerAttributes

    var body: some View {
      VStack(alignment: .leading, spacing: Space.s1) {
        Text(verbatim: attributes.recipeTitle)
          .bedrockType(.title3)
          .lineLimit(1)
        Text(verbatim: attributes.label)
          .bedrockType(.callout)
          .foregroundStyle(Brand.Colors.textMuted)
      }
    }
  }

  /// The time left: counting down while it runs, held while it's paused, and "Time's up" at the end.
  struct BrewTimerCountdown: View {
    let state: BrewTimerAttributes.ContentState
    var showPauseIcon = true

    var body: some View {
      if state.finished {
        Text(verbatim: Copy.brewing.timeUp.text)
          .foregroundStyle(Brand.Colors.dangerText)
      } else if let endsAt = state.endsAt {
        Text(timerInterval: Date.now...max(endsAt, Date.now), countsDown: true)
          .monospacedDigit()
      } else {
        HStack(spacing: Space.s1) {
          if showPauseIcon {
            Image(systemName: "pause.fill")
              .accessibilityHidden(true)
          }
          Text(
            Duration.seconds(state.remainingSeconds),
            format: .time(
              pattern: state.remainingSeconds >= 3600 ? .hourMinuteSecond : .minuteSecond)
          )
          .monospacedDigit()
        }
        .foregroundStyle(Brand.Colors.textMuted)
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(verbatim: Copy.brewMode.paused.text))
      }
    }
  }

  private struct BrewTimerProgress: View {
    let attributes: BrewTimerAttributes
    let state: BrewTimerAttributes.ContentState

    var body: some View {
      if let endsAt = state.endsAt, !state.finished {
        let start = endsAt.addingTimeInterval(-TimeInterval(attributes.totalSeconds))
        ProgressView(timerInterval: start...max(endsAt, start), countsDown: true) {
          EmptyView()
        } currentValueLabel: {
          EmptyView()
        }
        .tint(Brand.Colors.primary)
        .accessibilityHidden(true)
      } else if state.finished {
        // Time up is a state, so it takes `danger`.
        ProgressView(value: 1).tint(Brand.Colors.danger)
          .accessibilityHidden(true)
      } else {
        HStack {
          ProgressView(
            value: Double(state.remainingSeconds), total: Double(max(1, attributes.totalSeconds))
          )
          .tint(Brand.Colors.textMuted)
          .accessibilityHidden(true)
          Text(verbatim: Copy.brewMode.paused.text)
            .bedrockType(.caption)
            .foregroundStyle(Brand.Colors.textMuted)
        }
      }
    }
  }
#endif
