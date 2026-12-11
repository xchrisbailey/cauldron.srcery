import CauldronKit
import Foundation
import TearPBT
import TearPBTSwiftTesting
import Testing

@Suite("Timer properties")
struct TimerProperties {
  /// A timer label written into a step is detected as the duration it shows. Labels with hours
  /// leave out seconds, so those compare to the shown minutes.
  @Test(.tearProperty())
  func timerLabelIsDetected() throws {
    try checkProperty(Gen.int(in: 1...(72 * 3600))) { cx, seconds in
      let label = formatTimer(seconds)
      let hours = seconds / 3600
      let minutes = (seconds % 3600) / 60
      let shown = hours > 0 ? hours * 3600 + minutes * 60 : seconds
      let found = detectTimer("Simmer for \(label).")
      try cx.assert(
        found == shown, "\(label.debugDescription) detected as \(String(describing: found))")
    }
  }

  /// The step timer field shows a timer so that it reads back the same (#332).
  @Test func stepTimerFieldRoundTrips() {
    let locales = Gen.constantFrom(Locale(identifier: "en_US"), Locale(identifier: "de_DE"))
    withKnownIssue("#332: the field rounds to a tenth of a minute") {
      try checkProperty(
        Gen.tuple(Gen.int(in: 1...600), locales), config: PropertyConfig(failureDir: "none")
      ) { cx, pair in
        let (seconds, locale) = pair
        let text = stepTimerMinutesText(seconds, locale: locale)
        let read = readStepTimerEntry(minutes: text, locale: locale)
        try cx.assert(
          read == .set(seconds: seconds), "\(seconds) s shows \(text) and reads \(read)")
      }
    }
  }
}
