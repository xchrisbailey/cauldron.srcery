import Testing

// Linearity measured by growth, not by a wall-clock limit: a busy machine slows the small and the
// large input alike, so their ratio holds where an absolute limit fails (#351).

/// The quietest times of one piece of work at two input sizes.
struct Growth {
  let small: Duration
  let large: Duration
  let factor: Int
  /// How many rounds of both sizes were timed.
  let rounds: Int

  /// How many times longer the large input took than the small one.
  var ratio: Double { large / max(small, .nanoseconds(1)) }

  /// Linear work at `factor` times the input takes about `factor` times as long, quadratic work
  /// `factor²` times (64 at the default 8). Three times the linear ratio (24) leaves room for a
  /// noisy round on a loaded machine and still fails a quadratic scanner by more than double.
  var isLinear: Bool { ratio < Double(factor * 3) }
}

/// Times `work` at `small` and at `factor` times `small`, interleaved, and keeps the quietest of
/// each, as the `RecipeSearchIndex` performance tests do: other tests running beside this one
/// slow a round down, and the quietest is the least disturbed.
///
/// The small size runs `factor` times back to back and counts as their average, so both sides of
/// a round take about as long. On a machine with more busy threads than cores, a run short enough
/// to fit in one time slice goes uninterrupted while a longer one is shared, which made linear
/// work look several times worse (#368). What a busy machine still does mostly slows the large
/// run, so it makes linear work look worse rather than better.
///
/// Rounds go on past the first three only while the growth doesn't yet look linear, up to
/// `rounds`. Any round that ends past `budget` is the last, so a quadratic regression fails in
/// seconds instead of grinding through more rounds at the large size.
func growth(
  from small: Int, factor: Int = 8, rounds: Int = 15, budget: Duration = .seconds(3),
  _ work: (Int) async throws -> Void
) async rethrows -> Growth {
  let clock = ContinuousClock()
  let start = clock.now
  var measured = Growth(
    small: .seconds(Int64.max), large: .seconds(Int64.max), factor: factor, rounds: 0)
  for round in 1...rounds {
    let smallTook =
      try await clock.measure { for _ in 0..<factor { try await work(small) } } / factor
    let largeTook = try await clock.measure { try await work(small * factor) }
    measured = Growth(
      small: min(measured.small, smallTook), large: min(measured.large, largeTook), factor: factor,
      rounds: round)
    if start.duration(to: clock.now) > budget || (round >= 3 && measured.isLinear) { break }
  }
  return measured
}

/// Expects `work` to grow linearly between `small` and eight times `small`.
func expectLinear(
  _ label: String, from small: Int, sourceLocation: SourceLocation = #_sourceLocation,
  _ work: (Int) async throws -> Void
) async rethrows {
  let measured = try await growth(from: small, work)
  print(
    "\(label): \(small) took \(measured.small), \(small * measured.factor) took \(measured.large), "
      + "ratio \(measured.ratio)")
  #expect(
    measured.isLinear,
    "\(label) grew \(measured.ratio)× for \(measured.factor)× the input",
    sourceLocation: sourceLocation)
}

// MARK: The check itself

@Suite("Linear growth check")
struct LinearGrowthTests {
  /// One pass over the bytes, as a scanner should read a line.
  private static func scanOnce(_ count: Int) -> Int {
    let bytes = [UInt8](repeating: UInt8(ascii: "m"), count: count)
    var found = 0
    for byte in bytes where byte == UInt8(ascii: "m") { found &+= 1 }
    return found
  }

  /// Rescans from the start of the line at every byte: the regression this check is for.
  private static func rescanFromTheStart(_ count: Int) -> Int {
    let bytes = [UInt8](repeating: UInt8(ascii: "m"), count: count)
    var found = 0
    for end in bytes.indices {
      for byte in bytes[...end] where byte == UInt8(ascii: "m") { found &+= 1 }
    }
    return found
  }

  @Test func acceptsWorkThatGrowsLinearly() async {
    let measured = await growth(from: 50_000) { #expect(Self.scanOnce($0) == $0) }
    print("linear proof: ratio \(measured.ratio)")
    #expect(measured.isLinear, "ratio \(measured.ratio)")
  }

  // A budget it can't reach, so the verdict is the quietest of all 15 rounds and a busy machine
  // can't cut it to one noisy round.
  @Test func rejectsWorkThatGrowsQuadratically() async {
    let measured = await growth(from: 300, budget: .seconds(120)) {
      #expect(Self.rescanFromTheStart($0) == $0 * ($0 + 1) / 2)
    }
    print("quadratic proof: ratio \(measured.ratio) over \(measured.rounds) rounds")
    #expect(!measured.isLinear, "ratio \(measured.ratio)")
    // Work that doesn't look linear never stops early.
    #expect(measured.rounds == 15)
  }

  @Test func stopsAfterTheRoundThatRunsOverTheBudget() async {
    let measured = await growth(from: 300, budget: .zero) {
      #expect(Self.rescanFromTheStart($0) == $0 * ($0 + 1) / 2)
    }
    #expect(measured.rounds == 1)
  }
}
