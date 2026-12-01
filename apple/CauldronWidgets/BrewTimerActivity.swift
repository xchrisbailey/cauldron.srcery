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
              .font(.system(.title2, design: .monospaced, weight: .semibold))
          }
          DynamicIslandExpandedRegion(.bottom) {
            BrewTimerProgress(attributes: context.attributes, state: context.state)
          }
        } compactLeading: {
          Image(systemName: "timer").foregroundStyle(Brand.Colors.primary)
        } compactTrailing: {
          BrewTimerCountdown(state: context.state)
            .font(.system(.footnote, design: .monospaced, weight: .semibold))
            .frame(maxWidth: 52)
        } minimal: {
          Image(systemName: "timer").foregroundStyle(Brand.Colors.primary)
        }
      }
    }
  }

  private struct BrewTimerLockScreen: View {
    let attributes: BrewTimerAttributes
    let state: BrewTimerAttributes.ContentState

    var body: some View {
      VStack(alignment: .leading, spacing: Space.s3) {
        HStack(alignment: .firstTextBaseline) {
          BrewTimerTitle(attributes: attributes)
          Spacer()
          BrewTimerCountdown(state: state)
            .font(.system(.largeTitle, design: .monospaced, weight: .semibold))
        }
        BrewTimerProgress(attributes: attributes, state: state)
      }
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

    var body: some View {
      if state.finished {
        Text(verbatim: Copy.brewing.timeUp.text)
          .foregroundStyle(Brand.Colors.dangerText)
      } else if let endsAt = state.endsAt {
        Text(timerInterval: Date.now...max(endsAt, Date.now), countsDown: true)
          .monospacedDigit()
      } else {
        Text(Duration.seconds(state.remainingSeconds), format: .time(pattern: .minuteSecond))
          .monospacedDigit()
          .foregroundStyle(Brand.Colors.textMuted)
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
      } else if state.finished {
        // Time up is a state, so it takes `danger`.
        ProgressView(value: 1).tint(Brand.Colors.danger)
      } else {
        HStack {
          ProgressView(
            value: Double(state.remainingSeconds), total: Double(max(1, attributes.totalSeconds))
          )
          .tint(Brand.Colors.textMuted)
          Text(verbatim: Copy.brewMode.paused.text)
            .bedrockType(.caption)
            .foregroundStyle(Brand.Colors.textMuted)
        }
      }
    }
  }
#endif
