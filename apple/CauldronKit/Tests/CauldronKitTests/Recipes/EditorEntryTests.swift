import CauldronKit
import Foundation
import Testing

/// The correction fields of the editor. `readQuantityEntry` is ported from the `parseQuantity`
/// cases in `apps/web/test/recipe-form.test.ts`; the timer field from `StepRows.tsx`.
@Suite("Editor entry")
struct EditorEntryTests {
  // MARK: Quantity

  @Test func readsMixedNumbersRangesAndVulgarFractions() {
    #expect(readQuantityEntry("1 1/2") == .value(Quantity(min: 1.5, max: nil)))
    #expect(readQuantityEntry("2-3") == .value(Quantity(min: 2, max: 3)))
    #expect(readQuantityEntry("½") == .value(Quantity(min: 0.5, max: nil)))
    #expect(readQuantityEntry("3") == .value(Quantity(min: 3, max: nil)))
  }

  @Test func aBlankQuantityIsNoAmountAndJunkIsInvalid() {
    #expect(readQuantityEntry("") == .blank)
    #expect(readQuantityEntry("   ") == .blank)
    #expect(readQuantityEntry("abc") == .invalid)
  }

  @Test func theAmountAloneIsWhatTheFieldTakes() {
    // As in the web editor, the parser decides: a number or a word for one is an amount, and
    // anything it leaves as an item is not.
    #expect(readQuantityEntry("two") == .value(Quantity(min: 2, max: nil)))
    #expect(readQuantityEntry("1/0") == .invalid)
    #expect(readQuantityEntry("a few") == .invalid)
    // A range that runs backwards isn't one.
    #expect(readQuantityEntry("5-2") == .invalid)
  }

  @Test func aQuantityShownInTheFieldReadsBackTheSame() {
    for quantity in [
      Quantity(min: 1.5, max: nil), Quantity(min: 2, max: 3), Quantity(min: 0.25, max: nil),
    ] {
      let shown = quantityEntryText(quantity, unit: nil)
      #expect(readQuantityEntry(shown) == .value(quantity), "\(shown)")
    }
    #expect(quantityEntryText(Quantity(min: 2, max: 3), unit: nil) == "2-3")
  }

  @Test func metricQuantitiesAreShownAsDecimals() {
    #expect(quantityEntryText(Quantity(min: 250, max: nil), unit: .g) == "250")
    #expect(quantityEntryText(Quantity(min: 1.5, max: nil), unit: .l) == "1.5")
    #expect(readQuantityEntry("1.5") == .value(Quantity(min: 1.5, max: nil)))
  }

  // MARK: Decimal numbers

  private let point = Locale(identifier: "en_US")
  private let comma = Locale(identifier: "de_DE")

  @Test func aPointLocaleReadsAPointAndRefusesAnyComma() {
    #expect(readLocalDecimal("12.5", locale: point) == 12.5)
    #expect(readLocalDecimal(" 12.5 ", locale: point) == 12.5)
    #expect(readLocalDecimal("410", locale: point) == 410)
    // The comma groups thousands there, so "1,500" is not misread as 1.5.
    for typed in ["1,500", "1,000", "12,5", "1,000.5", ","] {
      #expect(readLocalDecimal(typed, locale: point) == nil, "\(typed)")
    }
  }

  @Test func aCommaLocaleReadsACommaAndRefusesAnyPoint() {
    #expect(readLocalDecimal("12,5", locale: comma) == 12.5)
    #expect(readLocalDecimal("410", locale: comma) == 410)
    // The point groups thousands there, so "1.000" is not misread as 1.
    for typed in ["1.000,5", "1.000", "12.5", "1,2,3", ","] {
      #expect(readLocalDecimal(typed, locale: comma) == nil, "\(typed)")
    }
  }

  @Test(arguments: [12.5, 0.1, 1999.75, 30, 0, 0.30000000000000004])
  func aNumberShownInAFieldReadsBackTheSame(number: Double) {
    for locale in [point, comma] {
      let shown = localDecimalField(number, locale: locale)
      #expect(readLocalDecimal(shown, locale: locale) == number, "\(shown)")
    }
    #expect(localDecimalField(12.5, locale: comma) == "12,5")
    #expect(localDecimalField(12.5, locale: point) == "12.5")
  }

  // MARK: Timer

  @Test func minutesBecomeSecondsRounded() {
    #expect(readStepTimerEntry(minutes: "25", locale: point) == .set(seconds: 1500))
    #expect(readStepTimerEntry(minutes: "1.5", locale: point) == .set(seconds: 90))
    #expect(readStepTimerEntry(minutes: " 10 ", locale: point) == .set(seconds: 600))
    #expect(readStepTimerEntry(minutes: "0.01", locale: point) == .set(seconds: 1))
  }

  @Test func aCommaIsTheDecimalPointOnlyWhereTheLocaleWritesOne() {
    #expect(readStepTimerEntry(minutes: "1,5", locale: comma) == .set(seconds: 90))
    #expect(readStepTimerEntry(minutes: "1,5,5", locale: comma) == .unchanged)
    #expect(readStepTimerEntry(minutes: "1.000,5", locale: comma) == .unchanged)
    // Where the comma groups thousands it is not a decimal mark.
    #expect(readStepTimerEntry(minutes: "1,5", locale: point) == .unchanged)
    #expect(stepTimerMinutesText(90, locale: comma) == "1,5")
    #expect(
      readStepTimerEntry(minutes: stepTimerMinutesText(90, locale: comma), locale: comma)
        == .set(seconds: 90))
  }

  @Test func aBlankZeroOrNegativeEntryRemovesTheTimer() {
    #expect(readStepTimerEntry(minutes: "", locale: point) == .clear)
    #expect(readStepTimerEntry(minutes: "  ", locale: point) == .clear)
    #expect(readStepTimerEntry(minutes: "0", locale: point) == .clear)
    #expect(readStepTimerEntry(minutes: "-5", locale: point) == .clear)
  }

  @Test func aTimerIsHeldToTheLimit() {
    #expect(
      readStepTimerEntry(minutes: "4320", locale: point) == .set(seconds: RecipeLimits.timerSeconds)
    )
    #expect(
      readStepTimerEntry(minutes: "99999", locale: point)
        == .set(seconds: RecipeLimits.timerSeconds))
    #expect(
      readStepTimerEntry(minutes: "1e300", locale: point)
        == .set(seconds: RecipeLimits.timerSeconds))
  }

  @Test func somethingThatIsNotANumberLeavesTheTimerAlone() {
    #expect(readStepTimerEntry(minutes: "abc", locale: point) == .unchanged)
    #expect(readStepTimerEntry(minutes: "1.2.3", locale: point) == .unchanged)
    #expect(readStepTimerEntry(minutes: "Infinity", locale: point) == .unchanged)
  }

  @Test func aTimerShowsInMinutesToTwoDecimals() {
    #expect(stepTimerMinutesText(nil, locale: point) == "")
    #expect(stepTimerMinutesText(1500, locale: point) == "25")
    #expect(stepTimerMinutesText(90, locale: point) == "1.5")
    #expect(stepTimerMinutesText(45, locale: point) == "0.75")
    #expect(stepTimerMinutesText(20, locale: point) == "0.33")
    #expect(stepTimerMinutesText(1, locale: point) == "0.02")
    #expect(stepTimerMinutesText(1, locale: comma) == "0,02")
    #expect(
      readStepTimerEntry(minutes: stepTimerMinutesText(1, locale: point), locale: point)
        == .set(seconds: 1))
    #expect(
      readStepTimerEntry(minutes: stepTimerMinutesText(1500, locale: point), locale: point)
        == .set(seconds: 1500))
  }
}
