import CauldronKit
import Foundation
import TearPBT
import TearPBTSwiftTesting
import Testing

@Suite("Date properties")
struct DateProperties {
  @Test(.tearProperty())
  func localDateArithmetic() throws {
    let date = Gen.record { d -> LocalDate? in
      LocalDate(
        year: try d.draw(.int(in: 1900...2200)), month: try d.draw(.int(in: 1...12)),
        day: try d.draw(.int(in: 1...31)))
    }
    try checkProperty(Gen.tuple(date, Gen.int(in: -800...800))) { cx, pair in
      guard let day = pair.0 else { return }
      let n = pair.1
      let later = day.adding(days: n)
      try cx.assert(LocalDate(day.description) == day, "\(day) does not read back")
      try cx.assert(day.days(until: later) == n, "days(until:) disagrees with adding(days:)")
      try cx.assert(later.adding(days: -n) == day, "adding(days:) is not reversible")
      try cx.assert(LocalDate(later.description) == later, "\(later) does not read back")
      let start = day.startOfWeek(startingOn: .sunday)
      try cx.assert(
        start.weekday == .sunday && start <= day && start.days(until: day) < 7,
        "\(day) starts its week on \(start)")
    }
  }
}
