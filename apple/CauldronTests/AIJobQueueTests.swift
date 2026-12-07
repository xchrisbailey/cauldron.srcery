import CauldronKit
import Foundation
import SwiftData
import Synchronization
import Testing

@testable import Cauldron
@testable import CauldronImports

let macrosJSON = #"{"servings":4,"calories":310,"protein":17,"carbs":18,"fat":19}"#
let estimatedMacros = Macros(calories: 310, protein: 17, carbs: 18, fat: 19)

/// Holds every request until `release()`, so two callers can be caught mid-flight.
private final class HeldTransport: AITransport {
  private let body: String
  private let count = Mutex(0)
  private let waiters = Mutex<[CheckedContinuation<Void, Never>]>([])

  init(answering body: String) {
    self.body = body
  }

  var requestCount: Int { count.withLock { $0 } }

  func release() {
    let held = waiters.withLock { held in
      defer { held = [] }
      return held
    }
    for waiter in held { waiter.resume() }
  }

  func send(_ request: URLRequest) async throws -> (status: Int, body: Data) {
    count.withLock { $0 += 1 }
    await withCheckedContinuation { waiter in waiters.withLock { $0.append(waiter) } }
    return (200, Data(body.utf8))
  }
}

@MainActor
@Suite("AI job queue")
struct AIJobQueueTests {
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

  private func body(_ request: URLRequest?) -> String {
    String(decoding: request?.httpBody ?? Data(), as: UTF8.self)
  }

  @Test func aQueuedEstimateFinishesWhenTheAICanBeReachedAgain() async throws {
    let recipe = recipe()
    AIJobQueue.enqueueMacros(for: recipe, in: context)
    #expect(recipe.macrosPending)
    #expect(AIJobQueue.waitingCount(in: context) == 1)

    // Offline: the job waits, untouched, and the recipe's macros are not guessed.
    let (ai, transport, _) = service([.offline, .status(200, answer(macrosJSON))])
    #expect(await AIJobQueue.drain(in: context, using: ai.estimator) == 0)
    let waiting = try #require(try jobs().first)
    #expect(waiting.status == .waiting && waiting.attempts == 0)
    #expect(recipe.macrosPending && recipe.macros == .none)

    // Back online.
    #expect(await AIJobQueue.drain(in: context, using: ai.estimator) == 1)
    #expect(try jobs().isEmpty)
    #expect(!recipe.macrosPending)
    #expect(recipe.macros == estimatedMacros)
    #expect(recipe.macrosSource == .estimated)
    #expect(
      body(transport.requests.last).contains(
        "Recipe: Shakshuka\\nServings: 4\\nIngredients:\\n- 6 large eggs"))
  }

  @Test(arguments: [nil, "bad-key"] as [String?])
  func aJobWaitsWithoutAKeyOrWithARefusedOne(key: String?) async throws {
    let recipe = recipe()
    AIJobQueue.enqueueMacros(for: recipe, in: context)
    let (ai, _, _) = service(key: key, [.status(403, "{}")])
    for _ in 0..<5 { await AIJobQueue.drain(in: context, using: ai.estimator) }
    let job = try #require(try jobs().first)
    #expect(job.status == .waiting && job.attempts == 0)
    #expect(recipe.macrosPending && recipe.macros == .none)
  }

  @Test func theOnDeviceModelIsNeverAskedForAnEstimate() async throws {
    let recipe = recipe()
    AIJobQueue.enqueueMacros(for: recipe, in: context)
    let (ai, _, _) = service(key: nil, [], onDevice: true)
    await AIJobQueue.drain(in: context, using: ai.estimator)
    #expect(recipe.macrosPending && recipe.macros == .none)
    await #expect(throws: RecipeAIError.unreachable) {
      try await OnDeviceRecipeAI().estimateMacros(
        MacroEstimateInput(title: nil, servings: nil, ingredients: ["6 eggs"]))
    }
  }

  @Test func aSpentQuotaStopsTheDrainSoLaterJobsArentTried() async throws {
    AIJobQueue.enqueueMacros(for: recipe("One"), in: context)
    AIJobQueue.enqueueMacros(for: recipe("Two"), in: context)
    let (ai, transport, _) = service([.status(429, "{}"), .status(200, answer(macrosJSON))])
    #expect(await AIJobQueue.drain(in: context, using: ai.estimator) == 0)
    #expect(transport.requests.count == 1)
    #expect(try jobs().count == 2)
    #expect(ai.status == .rateLimited)
  }

  @Test func badAnswersUseUpAttemptsAndTheThirdGivesUp() async throws {
    let recipe = recipe()
    AIJobQueue.enqueueMacros(for: recipe, in: context)
    let bad = ScriptedTransport.Reply.status(200, answer(#"{"nope":1}"#))
    let (ai, _, _) = service([bad, bad, bad])
    let start = Date.now
    await AIJobQueue.drain(in: context, using: ai.estimator, now: start)
    #expect(try jobs().first?.attempts == 1)
    #expect(try jobs().first?.status == .waiting)
    for step in 1...2 {
      let later = start.addingTimeInterval(Double(step) * (AIJobQueue.retryBackoff + 1))
      await AIJobQueue.drain(in: context, using: ai.estimator, now: later)
    }
    let job = try #require(try jobs().first)
    #expect(job.status == .failed && job.attempts == 3)
    #expect(!recipe.macrosPending)
    #expect(recipe.macros == .none)
    #expect(AIJobQueue.waitingCount(in: context) == 0)
  }

  @Test func oneRecipeIsOnlyQueuedOnce() throws {
    let recipe = recipe()
    AIJobQueue.enqueueMacros(for: recipe, in: context)
    AIJobQueue.enqueueMacros(for: recipe, in: context)
    #expect(try jobs().count == 1)
  }

  @Test func askingAgainAfterAFailureDoesNotPileUpFailedRows() throws {
    let recipe = recipe()
    AIJobQueue.enqueueMacros(for: recipe, in: context)
    try #require(try jobs().first).status = .failed
    recipe.macrosPending = false
    AIJobQueue.enqueueMacros(for: recipe, in: context)
    try context.save()
    let all = try jobs()
    #expect(all.count == 1 && all[0].status == .waiting && all[0].attempts == 0)
    #expect(recipe.macrosPending)
  }

  @Test(arguments: [MacrosSource.manual, .page])
  func anEstimateNeverReplacesTheCooksOrThePagesNumbers(source: MacrosSource) async throws {
    let recipe = recipe()
    AIJobQueue.enqueueMacros(for: recipe, in: context)
    // Typed in, or saved from an import, while the estimate waited. Even with gaps they stand.
    recipe.macros = Macros(calories: 500, protein: nil, carbs: nil, fat: nil)
    recipe.macrosSource = source
    let (ai, _, _) = service([.status(200, answer(macrosJSON))])
    await AIJobQueue.drain(in: context, using: ai.estimator)
    #expect(recipe.macros == Macros(calories: 500, protein: nil, carbs: nil, fat: nil))
    #expect(recipe.macrosSource == source)
    #expect(!recipe.macrosPending)
    #expect(try jobs().isEmpty)
  }

  @Test(arguments: [MacrosSource.manual, .page])
  func numbersThatArriveWhileTheAIIsThinkingStillStand(source: MacrosSource) async throws {
    let recipe = recipe()
    AIJobQueue.enqueueMacros(for: recipe, in: context)
    let keys = MemoryKeyStore("test-key")
    let transport = HeldTransport(answering: answer(macrosJSON))
    let ai = CloudRecipeAI(provider: .gemini, keys: keys, transport: transport) { "gemini-test" }
    let context = context

    let drain = Task { @MainActor in await AIJobQueue.drain(in: context, using: ai) }
    while transport.requestCount == 0 { await Task.yield() }
    recipe.macros = Macros(calories: 444, protein: 1, carbs: 2, fat: 3)
    recipe.macrosSource = source
    transport.release()
    _ = await drain.value

    #expect(recipe.macros.calories == 444 && recipe.macrosSource == source)
    #expect(!recipe.macrosPending)
  }

  @Test func anEstimateWithNothingInItLeavesTheRecipeAsItWas() async throws {
    let recipe = recipe()
    AIJobQueue.enqueueMacros(for: recipe, in: context)
    let empty = #"{"servings":null,"calories":null,"protein":null,"carbs":null,"fat":null}"#
    let (ai, _, _) = service([.status(200, answer(empty))])
    await AIJobQueue.drain(in: context, using: ai.estimator)
    #expect(recipe.macros == .none && recipe.macrosSource == nil)
    #expect(!recipe.macrosPending)
    #expect(try jobs().isEmpty)
  }

  @Test func aJobForABanishedOrEmptyRecipeIsDroppedWithoutAsking() async throws {
    let gone = recipe("Gone")
    AIJobQueue.enqueueMacros(for: gone, in: context)
    gone.deletedAt = .now
    let empty = RecipeRecord(title: "Empty")
    context.insert(empty)
    AIJobQueue.enqueueMacros(for: empty, in: context)
    let (ai, transport, _) = service([])
    await AIJobQueue.drain(in: context, using: ai.estimator)
    #expect(transport.requests.isEmpty)
    #expect(try jobs().isEmpty)
    #expect(!gone.macrosPending && !empty.macrosPending)
  }

  @Test func twoDrainsAtOnceAskOnceAndWriteOnce() async throws {
    let recipe = recipe()
    AIJobQueue.enqueueMacros(for: recipe, in: context)
    let keys = MemoryKeyStore("test-key")
    let transport = HeldTransport(answering: answer(macrosJSON))
    let ai = CloudRecipeAI(provider: .gemini, keys: keys, transport: transport) { "gemini-test" }
    let context = context

    let first = Task { @MainActor in await AIJobQueue.drain(in: context, using: ai) }
    // Let the first drain reach the network, then start a second while it waits there.
    while transport.requestCount == 0 { await Task.yield() }
    let second = await AIJobQueue.drain(in: context, using: ai)
    #expect(second == 0)
    transport.release()
    // The second call asked for another pass, which finds nothing left to do.
    #expect(await first.value == 1)
    #expect(transport.requestCount == 1)
    #expect(recipe.macros == estimatedMacros)
  }

  /// 0.3.x left these behind: a recipe marked waiting with no job (its job deleted on another
  /// device), and a waiting job. Both simply run.
  @Test func leftoverWaitingRecipesAndJobsRun() async throws {
    let orphan = recipe("Waiting with no job")
    orphan.macrosPending = true
    let leftover = recipe("Waiting with a job")
    let job = AIJobRecord()
    context.insert(job)
    job.recipe = leftover
    leftover.macrosPending = true
    try context.save()

    let (ai, _, _) = service([
      .status(200, answer(macrosJSON)), .status(200, answer(macrosJSON)),
    ])
    #expect(await AIJobQueue.drain(in: context, using: ai.estimator) == 2)
    #expect(orphan.macros == estimatedMacros && !orphan.macrosPending)
    #expect(leftover.macros == estimatedMacros && !leftover.macrosPending)
    #expect(try jobs().isEmpty)
  }

  @Test func aJobWhoseRecipeHasntArrivedWaitsAWeekBeforeItIsDropped() async throws {
    // Over sync a job can arrive before the recipe it is for.
    let job = AIJobRecord(kind: .recipeMacros)
    context.insert(job)
    let (ai, transport, _) = service([])
    #expect(await AIJobQueue.drain(in: context, using: ai.estimator) == 0)
    #expect(try jobs().count == 1)
    #expect(try jobs().first?.status == .waiting)
    #expect(transport.requests.isEmpty)

    let later = job.createdAt.addingTimeInterval(AIJobQueue.orphanGrace + 60)
    await AIJobQueue.drain(in: context, using: ai.estimator, now: later)
    #expect(try jobs().isEmpty)
  }

  @Test func anUnknownModelMakesEverythingWaitAndSaysSo() async throws {
    let one = recipe("One")
    AIJobQueue.enqueueMacros(for: one, in: context)
    AIJobQueue.enqueueMacros(for: recipe("Two"), in: context)
    let notFound = ScriptedTransport.Reply.status(
      404, #"{"error":{"code":404,"status":"NOT_FOUND"}}"#)
    let (ai, transport, _) = service([notFound, notFound, notFound])
    for _ in 0..<3 { await AIJobQueue.drain(in: context, using: ai.estimator) }
    // A mistyped model name costs no attempts and fails nothing.
    #expect(try jobs().count == 2)
    #expect(try jobs().allSatisfy { $0.status == .waiting && $0.attempts == 0 })
    #expect(one.macrosPending)
    #expect(transport.requests.count == 3)
    #expect(ai.status == .invalidModel)
  }

  // MARK: The retired Tracker's rows

  /// A store from 0.3.x can hold the Tracker's meal estimates and its diary entries waiting on
  /// them (decision 40). A drain leaves every one of them exactly as it was: nothing read and
  /// written back, requeued or deleted, and no job made for an entry, however long they wait.
  @Test func mealEstimatesAndDiaryEntriesAreLeftExactlyAsTheyWere() async throws {
    let stamped = Date(timeIntervalSince1970: 1_000)
    let entry = DiaryEntryRecord()
    entry.name = "eggs on toast"
    entry.sourceRaw = "described"
    entry.macrosPending = true
    entry.updatedAt = stamped
    context.insert(entry)
    let meal = AIJobRecord(kind: .mealEstimate)
    meal.input = "eggs on toast"
    meal.createdAt = stamped
    meal.updatedAt = stamped
    context.insert(meal)
    meal.diaryEntry = entry
    // A meal estimate cut off mid-run, one that gave up, and one whose entry is gone.
    let running = AIJobRecord(kind: .mealEstimate)
    running.statusRaw = AIJobStatus.running.rawValue
    running.attempts = 1
    running.createdAt = stamped
    running.updatedAt = stamped
    context.insert(running)
    let failed = AIJobRecord(kind: .mealEstimate)
    failed.statusRaw = AIJobStatus.failed.rawValue
    failed.attempts = 3
    failed.lastError = "bad answer"
    failed.createdAt = stamped
    failed.updatedAt = stamped
    context.insert(failed)
    // An entry still marked waiting whose job was deleted on another device.
    let orphanEntry = DiaryEntryRecord()
    orphanEntry.name = "a bowl of soup"
    orphanEntry.macrosPending = true
    orphanEntry.updatedAt = stamped
    context.insert(orphanEntry)
    // A recipe estimate in the same store, so the drain has real work to do.
    let recipe = recipe()
    AIJobQueue.enqueueMacros(for: recipe, in: context)
    try context.save()

    func snapshot() throws -> [String] {
      let jobs = try jobs().filter { $0.kindRaw == AIJobKind.mealEstimate.rawValue }
        .map {
          "\($0.id)|\($0.kindRaw)|\($0.statusRaw)|\($0.input ?? "-")|\($0.attempts)|"
            + "\($0.lastError ?? "-")|\($0.createdAt)|\($0.updatedAt)|"
            + "\($0.diaryEntry?.id.uuidString ?? "-")|\($0.recipe == nil)"
        }
      let entries = try context.fetch(FetchDescriptor<DiaryEntryRecord>()).map {
        "\($0.id)|\($0.name)|\($0.macrosPending)|\(String(describing: $0.calories))|"
          + "\($0.updatedAt)|\($0.aiJobs?.count ?? -1)"
      }
      return (jobs + entries).sorted()
    }
    let before = try snapshot()
    #expect(before.count == 5)

    // Stamp every row the drain changes, as the app's context does, and run it long after
    // the orphan grace so nothing is spared for being recent.
    let stamps = ChangeStamps(on: context) { Date(timeIntervalSince1970: 9_999_999) }
    let (ai, transport, _) = service([.status(200, answer(macrosJSON))])
    let later = Date.now.addingTimeInterval(AIJobQueue.orphanGrace * 4)
    #expect(await AIJobQueue.drain(in: context, using: ai.estimator, now: later) == 1)
    await AIJobQueue.drain(in: context, using: ai.estimator, now: later)
    withExtendedLifetime(stamps) {}

    #expect(try snapshot() == before)
    #expect(transport.requests.count == 1)
    #expect(!body(transport.requests.first).contains("eggs on toast"))
    #expect(recipe.macros == estimatedMacros)
    #expect(meal.kind == .mealEstimate)
    // Only recipe estimates count as waiting.
    #expect(AIJobQueue.waitingCount(in: context) == 0)
  }
}
