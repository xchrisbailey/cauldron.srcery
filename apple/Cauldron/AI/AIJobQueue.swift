import CauldronImports
import CauldronKit
import Foundation
import SwiftData

/// The recipe macro estimates waiting for the AI. A job waits for as long as the AI can't be
/// reached and runs when it can; an estimate is never guessed. Only a bad answer uses up
/// attempts.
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

  private static var draining = false
  private static var drainAgain = false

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

  /// Recipe estimates that haven't given up, oldest first. The kind is in the predicate, so a
  /// retired job is never even loaded.
  private static func waitingJobs() -> FetchDescriptor<AIJobRecord> {
    let kind = AIJobKind.recipeMacros.rawValue
    let failed = AIJobStatus.failed.rawValue
    return FetchDescriptor<AIJobRecord>(
      predicate: #Predicate { $0.kindRaw == kind && $0.statusRaw != failed },
      sortBy: [SortDescriptor(\.createdAt)])
  }

  /// Runs every waiting job, oldest first. It stops at the first one the AI can't be reached
  /// for, since the rest would only fail the same way. Returns how many finished.
  ///
  /// Only one drain runs at a time. A call that arrives while one is running asks it to go
  /// round again when it finishes, and returns at once.
  @discardableResult
  static func drain(
    in context: ModelContext, using ai: any RecipeAI, now: Date = .now
  ) async -> Int {
    guard !draining else {
      drainAgain = true
      return 0
    }
    draining = true
    defer { draining = false }
    var finished = 0
    repeat {
      drainAgain = false
      finished += await pass(in: context, using: ai, now: now)
    } while drainAgain
    return finished
  }

  private static func pass(in context: ModelContext, using ai: any RecipeAI, now: Date) async -> Int
  {
    requeueOrphans(in: context)
    guard let jobs = try? context.fetch(waitingJobs()) else { return 0 }
    var finished = 0
    for job in jobs {
      // A job left `running` was cut off by the app closing, and runs again.
      job.status = .running
      do {
        if try await run(job, in: context, using: ai, now: now) { finished += 1 }
      } catch {
        switch AIJobRules.decide(after: error, attempts: job.attempts) {
        case .wait:
          job.status = .waiting
          try? context.save()
          return finished
        case .retry:
          job.attempts += 1
          job.status = .waiting
          job.lastError = String(describing: error)
        case .fail:
          job.attempts += 1
          job.status = .failed
          job.lastError = String(describing: error)
          // Nothing is waiting any more, so the recipe stops saying so.
          job.recipe?.macrosPending = false
        }
      }
    }
    try? context.save()
    return finished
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

  /// Runs one job and writes its result. False when the job could only be left to wait.
  private static func run(
    _ job: AIJobRecord, in context: ModelContext, using ai: any RecipeAI, now: Date
  ) async throws(RecipeAIError) -> Bool {
    guard let recipe = job.recipe else {
      dropIfLongOrphaned(job, in: context, now: now)
      return false
    }
    // Held to the limits the web editor holds an ask to, so a long recipe isn't refused.
    let input = MacroEstimateInput.limited(
      title: recipe.title, servings: recipe.servings, lines: recipe.ingredients.map(\.original))
    // Numbers the cook typed or the page published stand, so there is nothing to ask.
    guard !recipe.isBanished, let input, !RecipeMacroEstimates.keepsOwnNumbers(recipe) else {
      recipe.macrosPending = false
      context.delete(job)
      return true
    }
    let macros = try await ai.estimateMacros(input)
    // The cook may have typed their own while this was asked. Theirs stand. An estimate with
    // nothing in it (the lines weren't food) leaves the recipe as it was.
    if !RecipeMacroEstimates.keepsOwnNumbers(recipe), macros != .none {
      recipe.macros = macros
      recipe.macrosSource = .estimated
    }
    recipe.macrosPending = false
    context.delete(job)
    return true
  }

  /// A job whose recipe can't be found is left to wait: over sync the job can arrive before
  /// the recipe. After a week it is taken to be gone for good.
  private static func dropIfLongOrphaned(_ job: AIJobRecord, in context: ModelContext, now: Date) {
    job.status = .waiting
    if now.timeIntervalSince(job.createdAt) > orphanGrace { context.delete(job) }
  }
}
