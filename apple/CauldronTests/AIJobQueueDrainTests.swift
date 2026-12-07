import CauldronKit
import Foundation
import SwiftData
import Synchronization
import Testing

@testable import Cauldron
@testable import CauldronImports

/// Holds the first request until `release()` and answers the rest at once, so a test can act
/// while a drain is waiting on the AI. Counts what it was sent.
private final class GateTransport: AITransport {
  private let body: String
  private let count = Mutex(0)
  private let gate = Mutex<CheckedContinuation<Void, Never>?>(nil)
  private let opened = Mutex(false)

  init(answering json: String) {
    body = answer(json)
  }

  var requestCount: Int { count.withLock { $0 } }
  var isHolding: Bool { gate.withLock { $0 != nil } }

  func release() {
    opened.withLock { $0 = true }
    gate.withLock { held in
      held?.resume()
      held = nil
    }
  }

  func send(_ request: URLRequest) async throws -> (status: Int, body: Data) {
    let first = count.withLock { count in
      count += 1
      return count == 1
    }
    if first && !opened.withLock({ $0 }) {
      await withCheckedContinuation { waiter in gate.withLock { $0 = waiter } }
    }
    return (200, Data(body.utf8))
  }
}

private let badJSON = #"{"nope":1}"#
private let otherJSON = #"{"servings":4,"calories":999,"protein":1,"carbs":1,"fat":1}"#

/// How a drain behaves around the paid calls it makes: what it never asks, how often it asks,
/// through which provider, and what it does when the store changes under it.
@MainActor
@Suite("AI job queue drains")
struct AIJobQueueDrainTests {
  private let container: ModelContainer
  private var context: ModelContext { container.mainContext }

  init() throws {
    container = try CauldronStore.container(.inMemory)
  }

  private func recipe(_ title: String = "Shakshuka") -> RecipeRecord {
    let recipe = RecipeRecord(title: title)
    recipe.servings = 4
    recipe.ingredients = [
      Ingredient(
        section: nil, quantity: nil, unit: nil, item: "eggs", note: nil, optional: false,
        alt: nil, original: "6 large eggs", itemKey: "egg")
    ]
    context.insert(recipe)
    return recipe
  }

  private func jobs() throws -> [AIJobRecord] {
    try context.fetch(FetchDescriptor<AIJobRecord>())
  }

  private func client(_ transport: some AITransport) -> CloudRecipeAI {
    CloudRecipeAI(provider: .gemini, keys: MemoryKeyStore("k"), transport: transport) { "m" }
  }

  private func untilHolding(_ transport: GateTransport) async {
    while !transport.isHolding { await Task.yield() }
  }

  // MARK: A recipe that no longer waits

  /// Another device finished the estimate, or a 0.3.x job outlived it: the job is dropped
  /// without a paid call, and the numbers stay.
  @Test func aJobForARecipeThatNoLongerWaitsIsDroppedWithoutAsking() async throws {
    let recipe = recipe()
    recipe.macros = estimatedMacros
    recipe.macrosSource = .estimated
    let job = AIJobRecord(kind: .recipeMacros)
    context.insert(job)
    job.recipe = recipe
    try context.save()
    #expect(!recipe.macrosPending)

    let (ai, transport, _) = service([.status(200, answer(otherJSON))])
    await AIJobQueue.drain(in: context, using: ai.estimator)
    #expect(transport.requests.isEmpty)
    #expect(recipe.macros == estimatedMacros && recipe.macrosSource == .estimated)
    #expect(try jobs().isEmpty)
  }

  /// The cook's own ask marks the recipe waiting, so it can still estimate it again.
  @Test func theCooksAskStillEstimatesAgain() async throws {
    let recipe = recipe()
    recipe.macros = estimatedMacros
    recipe.macrosSource = .estimated
    let (ai, transport, _) = service([.status(200, answer(otherJSON))])
    await RecipeMacroEstimates.estimate(recipe, in: context, using: ai)
    #expect(transport.requests.count == 1)
    #expect(recipe.macros.calories == 999 && recipe.macrosSource == .estimated)
  }

  // MARK: How often it asks

  /// A second drain asked for while the first waits on the AI folds into it, and the extra pass
  /// doesn't ask about the job again after its bad answer.
  @Test func aJobIsAskedAtMostOncePerDrainEvenWhenAskedAgainMidway() async throws {
    AIJobQueue.enqueueMacros(for: recipe(), in: context)
    let transport = GateTransport(answering: badJSON)
    let ai = client(transport)
    let context = context
    let first = Task { @MainActor in await AIJobQueue.drain(in: context, using: ai) }
    await untilHolding(transport)
    #expect(await AIJobQueue.drain(in: context, using: ai) == 0)
    transport.release()
    _ = await first.value
    #expect(transport.requestCount == 1)
    #expect(try jobs().first?.attempts == 1)
  }

  /// The triggers that fire together at launch (coming forward, the network) each drain; a job
  /// that just got a bad answer isn't asked again until the backoff has passed.
  @Test func backToBackDrainsDontRetryABadAnswerAtOnce() async throws {
    AIJobQueue.enqueueMacros(for: recipe(), in: context)
    let start = Date.now
    let (ai, transport, _) = service([
      .status(200, answer(badJSON)), .status(200, answer(macrosJSON)),
    ])
    await AIJobQueue.drain(in: context, using: ai.estimator, now: start)
    await AIJobQueue.drain(in: context, using: ai.estimator, now: start.addingTimeInterval(1))
    #expect(transport.requests.count == 1)
    let later = start.addingTimeInterval(AIJobQueue.retryBackoff + 1)
    #expect(await AIJobQueue.drain(in: context, using: ai.estimator, now: later) == 1)
    #expect(transport.requests.count == 2)
  }

  // MARK: Which provider

  /// Saving a key or switching provider while a drain runs: the jobs it hasn't reached yet are
  /// asked through the newest caller's estimator.
  @Test func aDrainAskedAgainWithAnotherEstimatorUsesItForTheRest() async throws {
    let one = recipe("One")
    let two = recipe("Two")
    AIJobQueue.enqueueMacros(for: one, in: context)
    try context.save()
    AIJobQueue.enqueueMacros(for: two, in: context)
    try context.save()
    let old = GateTransport(answering: macrosJSON)
    let new = GateTransport(answering: otherJSON)
    new.release()
    let context = context
    let oldAI = client(old)
    let first = Task { @MainActor in await AIJobQueue.drain(in: context, using: oldAI) }
    await untilHolding(old)
    await AIJobQueue.drain(in: context, using: client(new))
    old.release()
    #expect(await first.value == 2)
    #expect(old.requestCount == 1 && new.requestCount == 1)
    #expect(one.macros == estimatedMacros && two.macros.calories == 999)
  }

  // MARK: The store changing under it

  private struct Refused: Error {}

  /// A store that refuses the answer: the recipe's fields are put back (the context is shared,
  /// so nothing else is rolled back) and the lost answer counts as an attempt, so a store that
  /// keeps refusing can't buy estimates for ever.
  @Test func anAnswerTheStoreRefusesIsPutBackAndCountsAsAnAttempt() async throws {
    let recipe = recipe()
    AIJobQueue.enqueueMacros(for: recipe, in: context)
    try context.save()
    let (ai, transport, _) = service(Array(repeating: .status(200, answer(macrosJSON)), count: 6))
    var now = Date.now
    await AIJobQueue.drain(in: context, using: ai.estimator, now: now) { _ in throw Refused() }
    #expect(recipe.macros == .none && recipe.macrosSource == nil && recipe.macrosPending)
    #expect(try jobs().first?.attempts == 1)

    for _ in 0..<4 {
      now = now.addingTimeInterval(AIJobQueue.retryBackoff + 1)
      await AIJobQueue.drain(in: context, using: ai.estimator, now: now) { _ in throw Refused() }
    }
    #expect(transport.requests.count == AIJobRules.maxAttempts)
    let job = try #require(try jobs().first)
    #expect(job.status == .failed && job.attempts == AIJobRules.maxAttempts)
    #expect(recipe.macros == .none && !recipe.macrosPending)
  }

  /// A job deleted elsewhere (sync, another device) while an earlier one waited on the AI is
  /// skipped, not asked about or written to.
  @Test func aJobDeletedWhileAnotherWaitedIsSkipped() async throws {
    let one = recipe("One")
    let two = recipe("Two")
    AIJobQueue.enqueueMacros(for: one, in: context)
    try context.save()
    AIJobQueue.enqueueMacros(for: two, in: context)
    try context.save()
    let doomed = try #require(AIJobQueue.macroJobs(of: two).first?.id)
    let transport = GateTransport(answering: macrosJSON)
    let ai = client(transport)
    let context = context
    let drain = Task { @MainActor in await AIJobQueue.drain(in: context, using: ai) }
    await untilHolding(transport)

    let elsewhere = ModelContext(container)
    for job in try elsewhere.fetch(FetchDescriptor<AIJobRecord>()) where job.id == doomed {
      elsewhere.delete(job)
    }
    try elsewhere.save()
    transport.release()

    #expect(await drain.value == 1)
    #expect(transport.requestCount == 1)
    #expect(one.macros == estimatedMacros)
    #expect(two.macros == .none)
  }
}
