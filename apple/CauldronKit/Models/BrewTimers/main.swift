import CauldronKit
import Foundation
import Synchronization
import TearHost

// A tear model of `BrewTimerBoard`: tear starts, pauses, resumes, extends and resets two
// steps' timers while a fake clock moves, and checks after every step that no timer has more
// time left than it was set for less the time it has run, and that none finishes early.
// Run it with `make test-models` (docs/native/tear.md).

enum BrewAction: Codable, Sendable {
  case start(step: Int, seconds: Int)
  case pause(step: Int)
  case resume(step: Int)
  case addMinute(step: Int)
  case reset(step: Int)
  /// Time passes, then the tick marks due timers done, as `BrewTimers` does every second.
  case wait(ms: Int)
}

struct BrewSnapshot: Encodable, Sendable {
  var nowMs: Int
  var timers: [String]
}

/// The real board on a clock counted in whole milliseconds, so it never drifts. The planted
/// bug (`--plant-bug`) finishes timers a second early.
final class BrewApp: TearHostApp {
  struct Board {
    var board: BrewTimerBoard
    var nowMs = 0
    var now: Date { Date(timeIntervalSince1970: 1_000_000 + Double(nowMs) / 1000) }
  }

  let state: Mutex<Board>
  let finishesEarly: Bool

  init(ctx: HostCtx) throws {
    finishesEarly = ctx.bug == "early"
    state = Mutex(Board(board: BrewTimerBoard(recipeID: UUID(), recipeTitle: "Soup")))
  }

  func act(_ action: BrewAction, ctx: HostCtx) throws -> [Int] {
    state.withLock { s in
      switch action {
      case .start(let step, let seconds): s.board.start(step: step, seconds: seconds, now: s.now)
      case .pause(let step): s.board.pause(step: step, now: s.now)
      case .resume(let step): s.board.resume(step: step, now: s.now)
      case .addMinute(let step): s.board.addMinute(step: step, now: s.now)
      case .reset(let step): s.board.reset(step: step)
      case .wait(let ms):
        s.nowMs += ms
        return s.board.finishDue(now: finishesEarly ? s.now.addingTimeInterval(1) : s.now)
      }
      return []
    }
  }

  func observe(ctx: HostCtx) -> BrewSnapshot? {
    state.withLock { s in
      BrewSnapshot(
        nowMs: s.nowMs,
        timers: s.board.timers.map {
          "\($0.step): \($0.state) of \($0.totalSeconds) s, "
            + "\(s.board.remaining(of: $0.step, now: s.now)) s left"
        })
    }
  }

  func timer(_ step: Int) -> BrewTimer? { state.withLock { $0.board.timer(for: step) } }
  func remaining(_ step: Int) -> Int {
    state.withLock { $0.board.remaining(of: step, now: $0.now) }
  }
}

/// What the board doesn't keep: how long each step's timer has run since it was started, and
/// whether it has been paused since.
struct BrewModelState: Sendable, Equatable, Encodable {
  var elapsedMs = [0, 0]
  var paused = [false, false]
}

struct BrewTimerModel: TearTest {
  typealias State = BrewModelState
  typealias Action = BrewAction

  func info() -> TestInfo {
    TestInfo(
      id: "brew-timers", description: "two steps' timers on a fake clock", maxSteps: 24,
      bug: "early", hosts: ["brew"])
  }

  func hosts() -> [String: AnyTearHost] { ["brew": AnyTearHost(BrewApp.self)] }

  func state() -> BrewModelState { BrewModelState() }

  func choices(_ w: World<BrewModelState>) -> [Choice<BrewAction>] {
    var choices: [Choice<BrewAction>] = [
      .exact(.wait(ms: 400), weight: 3), .exact(.wait(ms: 1000)), .exact(.wait(ms: 30_000)),
    ]
    for step in 0..<2 {
      choices += [
        .exact(.start(step: step, seconds: 5), weight: 2), .exact(.start(step: step, seconds: 60)),
        .exact(.pause(step: step), weight: 2), .exact(.resume(step: step), weight: 2),
        .exact(.addMinute(step: step)), .exact(.reset(step: step)),
      ]
    }
    return choices
  }

  func act(_ w: inout World<BrewModelState>, _ action: BrewAction) throws {
    let app = w.app("brew", BrewApp.self)
    func isRunning(_ step: Int) -> Bool {
      if case .running = app.timer(step)?.state { true } else { false }
    }
    switch action {
    case .start(let step, _):
      let state = app.timer(step)?.state
      if state == nil || state == .done { w.state.restart(step) }
    case .reset(let step): w.state.restart(step)
    case .pause(let step): if isRunning(step) { w.state.paused[step] = true }
    case .wait(let ms): for step in 0..<2 where isRunning(step) { w.state.elapsedMs[step] += ms }
    case .resume, .addMinute: break
    }
    _ = w.send("brew", action)
  }

  func check(_ w: World<BrewModelState>) throws {
    let app = w.app("brew", BrewApp.self)
    for step in 0..<2 {
      guard let timer = app.timer(step) else { continue }
      let elapsed = w.state.elapsedMs[step]
      let budget = timer.totalSeconds * 1000
      if timer.state == .done {
        try assert(
          elapsed >= budget, "not-done-early", "step \(step) done after \(elapsed) of \(budget) ms")
        continue
      }
      // Time left reads in whole seconds, rounded up: under a second of slack.
      let left = app.remaining(step) * 1000
      if left + elapsed >= budget + 1000 && w.state.paused[step] {
        throw TestFailure.knownBug("pause-rounds-up", issue: "#331")
      }
      try assert(
        left + elapsed < budget + 1000, "no-time-gained",
        "step \(step): \(left) ms left after \(elapsed) ms of \(budget) ms")
    }
  }
}

extension BrewModelState {
  mutating func restart(_ step: Int) {
    elapsedMs[step] = 0
    paused[step] = false
  }
}

serveTests(BrewTimerModel())
