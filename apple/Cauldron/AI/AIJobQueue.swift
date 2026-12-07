import CauldronImports
import CauldronKit
import Foundation
import OSLog
import SwiftData

/// The recipe macro estimates waiting for the AI. A job waits for as long as the AI can't be
/// reached and runs when it can; an estimate is never guessed. Only a bad answer uses up
/// attempts, and an attempt that used one isn't tried again until `retryBackoff` has passed.
///
/// Jobs sync, so the same one can run on two devices. Everything a job writes is therefore
/// something that reads the same however often it is written: a recipe's macros. A job never
/// inserts rows.
///
/// Only `recipeMacros` jobs are fetched, run, counted, requeued or dropped. A store from 0.3.x
/// can also hold the retired Tracker's `mealEstimate` jobs and diary entries waiting on them;
/// the queue never reads or writes those (decision 40).
@MainActor
enum AIJobQueue {
  /// How long a job is kept while the recipe it is for can't be found. Its record may still be
  /// on its way from another device.
  static let orphanGrace: TimeInterval = 7 * 24 * 60 * 60
  /// How long a job that got a bad answer waits before it is asked again. The app drains on
  /// several triggers that can fire together (coming forward, the network returning), and each
  /// ask is a paid call, so a retry is never sent straight after the last one.
  static let retryBackoff: TimeInterval = 15 * 60

  private static let log = Logger(subsystem: "computer.srcery.cauldron", category: "ai")

  /// A drain in progress on a context: whether another caller asked it to go round again, and
  /// the estimator the newest caller gave, which every job from then on is asked through.
  private struct Drain {
    var again = false
    var ai: any RecipeAI
  }

  private static var drains: [ObjectIdentifier: Drain] = [:]

  /// Queues a macro estimate for `recipe`, unless one is already waiting. A job that gave up
  /// is replaced by the new one, so asking again after a failure doesn't pile up failed rows.
  static func enqueueMacros(for recipe: RecipeRecord, in context: ModelContext) {
    recipe.macrosPending = true
    let jobs = macroJobs(of: recipe)
    guard !jobs.contains(where: { $0.status != .failed }) else { return }
    for failed in jobs { context.delete(failed) }
    let job = AIJobRecord(kind: .recipeMacros)
    context.insert(job)
    job.recipe = recipe
  }

  /// How many recipe estimates are waiting.
  static func waitingCount(in context: ModelContext) -> Int {
    (try? context.fetchCount(waitingJobs())) ?? 0
  }

  static func macroJobs(of recipe: RecipeRecord) -> [AIJobRecord] {
    (recipe.aiJobs ?? []).filter { $0.kind == .recipeMacros }
  }

  /// Recipe estimates that haven't given up, oldest first: what the queue runs and Settings
  /// counts. The kind is in the predicate, so a retired job is never even loaded.
  nonisolated static func waitingJobs() -> FetchDescriptor<AIJobRecord> {
    let kind = AIJobKind.recipeMacros.rawValue
    let failed = AIJobStatus.failed.rawValue
    return FetchDescriptor<AIJobRecord>(
      predicate: #Predicate { $0.kindRaw == kind && $0.statusRaw != failed },
      sortBy: [SortDescriptor(\.createdAt)])
  }

  /// Runs every waiting job, oldest first. It stops at the first one the AI can't be reached
  /// for, since the rest would only fail the same way. Returns how many finished.
  ///
  /// Only one drain runs on a context at a time. A call that arrives while one is running asks
  /// it to go round again, with the newer caller's `ai`, and returns at once. However many
  /// times it goes round, a drain asks about each job at most once.
  ///
  /// `save` is how the context is saved; tests pass one that fails.
  @discardableResult
  static func drain(
    in context: ModelContext, using ai: any RecipeAI, now: Date = .now,
    save: (ModelContext) throws -> Void = { try $0.save() }
  ) async -> Int {
    let key = ObjectIdentifier(context)
    guard drains[key] == nil else {
      drains[key]?.again = true
      drains[key]?.ai = ai
      return 0
    }
    drains[key] = Drain(ai: ai)
    defer { drains[key] = nil }
    var asked: Set<UUID> = []
    var finished = 0
    repeat {
      drains[key]?.again = false
      finished += await pass(in: context, now: now, asked: &asked, save: save)
    } while drains[key]?.again == true
    return finished
  }

  private static func pass(
    in context: ModelContext, now: Date, asked: inout Set<UUID>,
    save: (ModelContext) throws -> Void
  ) async -> Int {
    requeueOrphans(in: context)
    guard let waiting = try? context.fetch(waitingJobs()) else { return 0 }
    var finished = 0
    for id in waiting.map(\.id) where !asked.contains(id) {
      // An earlier job's ask was awaited, so this one may have been deleted (by sync, or on
      // another device) since the fetch.
      guard let job = liveJob(id, in: context) else { continue }
      if job.attempts > 0, now.timeIntervalSince(job.updatedAt) < retryBackoff { continue }
      guard let ai = drains[ObjectIdentifier(context)]?.ai else { break }
      // A job left `running` was cut off by the app closing, and runs again.
      job.status = .running
      do {
        switch try await run(job, in: context, using: ai, now: now, save: save) {
        case .finished:
          asked.insert(id)
          finished += 1
        case .askedAndKept:
          asked.insert(id)
        case .waiting:
          break
        }
      } catch {
        // The job may have gone while the AI was asked.
        guard let job = liveJob(id, in: context) else { continue }
        switch AIJobRules.decide(after: error, attempts: job.attempts) {
        case .wait:
          job.status = .waiting
          commit(context, save: save)
          return finished
        case .retry, .fail:
          asked.insert(id)
          countAttempt(job, error: String(describing: error), now: now)
          commit(context, save: save)
        }
      }
    }
    return finished
  }

  /// A bad answer, or one that couldn't be stored: uses up an attempt, stamped so the job waits
  /// `retryBackoff` before the next. The last attempt gives up, and the recipe stops saying it
  /// is waiting.
  private static func countAttempt(_ job: AIJobRecord, error: String, now: Date) {
    job.attempts += 1
    job.lastError = error
    job.updatedAt = now
    if job.attempts >= AIJobRules.maxAttempts {
      job.status = .failed
      if let recipe = job.recipe, recipe.macrosPending { recipe.macrosPending = false }
    } else {
      job.status = .waiting
    }
  }

  /// A recipe marked as waiting with no job behind it would wait for ever. That happens when a
  /// job was deleted on another device, or left so by 0.3.x. It gets a new job. One whose job
  /// failed is not asked again: a recipe the AI always fails on would otherwise cost a paid call
  /// on every drain. It shows the failure, and the cook's tap starts a fresh job. Diary entries
  /// waiting the same way belong to the retired Tracker and are left alone.
  private static func requeueOrphans(in context: ModelContext) {
    let recipes =
      (try? context.fetch(FetchDescriptor<RecipeRecord>(predicate: #Predicate { $0.macrosPending })))
      ?? []
    for recipe in recipes where macroJobs(of: recipe).isEmpty {
      enqueueMacros(for: recipe, in: context)
    }
  }

  private enum Ran {
    /// The job is done with: its numbers written, or nothing left to ask.
    case finished
    /// The AI answered but the answer couldn't be stored; the attempt was counted.
    case askedAndKept
    /// Nothing was asked: the job waits for its recipe to arrive.
    case waiting
  }

  /// Runs one job and writes its result.
  private static func run(
    _ job: AIJobRecord, in context: ModelContext, using ai: any RecipeAI, now: Date,
    save: (ModelContext) throws -> Void
  ) async throws(RecipeAIError) -> Ran {
    guard let recipe = job.recipe else {
      dropIfLongOrphaned(job, in: context, now: now, save: save)
      return .waiting
    }
    // Held to the limits the web editor holds an ask to, so a long recipe isn't refused.
    let input = MacroEstimateInput.limited(
      title: recipe.title, servings: recipe.servings, lines: recipe.ingredients.map(\.original))
    // Nothing to ask: the recipe stopped waiting (another device finished it, or a 0.3.x job
    // outlived its estimate), is banished, has nothing to estimate from, or holds numbers the
    // cook typed or the page published, which stand.
    guard recipe.macrosPending, !recipe.isBanished, let input,
      !RecipeMacroEstimates.keepsOwnNumbers(recipe)
    else {
      if recipe.macrosPending { recipe.macrosPending = false }
      context.delete(job)
      commit(context, save: save)
      return .finished
    }
    let jobID = job.id
    let recipeID = recipe.id
    let macros = try await ai.estimateMacros(input)
    // Sync may have deleted either while the AI was asked.
    guard let job = liveJob(jobID, in: context), let recipe = liveRecipe(recipeID, in: context)
    else { return .finished }
    let previous = (recipe.macros, recipe.macrosSource, recipe.macrosPending)
    // Another device may have finished it, or the cook typed their own, while this was asked.
    // Theirs stand. An estimate with nothing in it (the lines weren't food) leaves the recipe
    // as it was.
    if recipe.macrosPending, !RecipeMacroEstimates.keepsOwnNumbers(recipe), macros != .none {
      recipe.macros = macros
      recipe.macrosSource = .estimated
    }
    if recipe.macrosPending { recipe.macrosPending = false }
    do {
      try save(context)
    } catch {
      // As the search keywords do: the context is shared, so only this recipe's fields are put
      // back, not rolled back. The paid answer is lost, so it counts as an attempt.
      log.error("A macro estimate couldn't be saved: \(error.localizedDescription)")
      (recipe.macros, recipe.macrosSource, recipe.macrosPending) = previous
      countAttempt(job, error: String(describing: error), now: now)
      return .askedAndKept
    }
    // The recipe has its numbers and no longer waits, so if this delete isn't stored the job
    // is dropped next time without asking.
    context.delete(job)
    commit(context, save: save)
    return .finished
  }

  /// Saves bookkeeping. A store that refuses is logged; the change stays in the context for the
  /// next save, so nothing is asked twice for it in this session.
  static func commit(
    _ context: ModelContext, save: (ModelContext) throws -> Void = { try $0.save() }
  ) {
    do {
      try save(context)
    } catch {
      log.error("The estimate queue couldn't be saved: \(error.localizedDescription)")
    }
  }

  private static func liveJob(_ id: UUID, in context: ModelContext) -> AIJobRecord? {
    var descriptor = FetchDescriptor<AIJobRecord>(predicate: #Predicate { $0.id == id })
    descriptor.fetchLimit = 1
    return try? context.fetch(descriptor).first
  }

  private static func liveRecipe(_ id: UUID, in context: ModelContext) -> RecipeRecord? {
    var descriptor = FetchDescriptor<RecipeRecord>(predicate: #Predicate { $0.id == id })
    descriptor.fetchLimit = 1
    return try? context.fetch(descriptor).first
  }

  /// A job whose recipe can't be found is left to wait: over sync the job can arrive before
  /// the recipe. After a week it is taken to be gone for good.
  private static func dropIfLongOrphaned(
    _ job: AIJobRecord, in context: ModelContext, now: Date, save: (ModelContext) throws -> Void
  ) {
    job.status = .waiting
    if now.timeIntervalSince(job.createdAt) > orphanGrace { context.delete(job) }
    commit(context, save: save)
  }
}
