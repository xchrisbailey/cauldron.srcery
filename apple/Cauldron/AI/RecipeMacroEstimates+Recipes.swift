import CauldronImports
import CauldronKit
import Foundation
import SwiftData

/// Estimating a saved recipe's macros from its ingredients: when it can be asked for, asking,
/// and what its page shows meanwhile. Every estimate for a saved recipe goes through
/// `AIJobQueue`, so the button and a late answer take one path. They are never filled from the
/// on-device model: `RecipeAIService.estimator` is the cloud provider alone.
extension RecipeMacroEstimates {
  /// What a recipe's page shows of the estimate.
  enum State: Equatable {
    /// Nothing to offer: it is banished, has no ingredients, has all its macros, or has
    /// numbers the cook typed or the page published, which an estimate never replaces.
    case hidden
    /// Can be asked for now.
    case idle
    /// Asked for and not answered yet (the AI out of reach, or the answer on its way).
    case waiting
    /// The last try gave up after bad answers. Asking again starts a fresh one.
    case failed
  }

  /// Whether `recipe` has an ingredient to estimate from and isn't banished.
  static func canEstimate(_ recipe: RecipeRecord) -> Bool {
    !recipe.isBanished && recipe.ingredients.contains { !$0.original.isEmpty }
  }

  /// Whether `recipe` holds numbers the cook typed or its page published. An estimate never
  /// replaces those, even where they have gaps.
  static func keepsOwnNumbers(_ recipe: RecipeRecord) -> Bool {
    let own = recipe.macrosSource == .manual || recipe.macrosSource == .page
    return own && recipe.macros != .none
  }

  /// Whether the last estimate for `recipe` gave up: it has jobs, and every one failed. A
  /// recipe still marked waiting with only a failed job (another device's flag, or one left by
  /// 0.3.x) is shown as failed with the button, never quietly asked again: only the cook's tap
  /// starts a fresh job.
  static func gaveUp(_ recipe: RecipeRecord) -> Bool {
    let jobs = AIJobQueue.macroJobs(of: recipe)
    return !jobs.isEmpty && jobs.allSatisfy { $0.status == .failed }
  }

  static func state(of recipe: RecipeRecord) -> State {
    let failed = gaveUp(recipe)
    if recipe.macrosPending && !failed { return .waiting }
    guard canEstimate(recipe), !keepsOwnNumbers(recipe) else { return .hidden }
    guard MacroKey.allCases.contains(where: { recipe.macros[$0] == nil }) else { return .hidden }
    return failed ? .failed : .idle
  }

  /// Whether `recipe` has ingredients and no numbers at all, and nothing is waiting or has
  /// given up for it: what an estimate queued after a save, an import or Settings is for.
  static func isMissingMacros(_ recipe: RecipeRecord) -> Bool {
    recipe.macros == .none && canEstimate(recipe) && !recipe.macrosPending && !gaveUp(recipe)
  }

  /// Queues an estimate for a saved recipe that `isMissingMacros` picks, and does nothing
  /// otherwise. Returns whether it queued one; the caller runs the queue.
  @discardableResult
  static func requestIfMissing(for recipe: RecipeRecord, in context: ModelContext) -> Bool {
    guard isMissingMacros(recipe) else { return false }
    AIJobQueue.enqueueMacros(for: recipe, in: context)
    try? context.save()
    return true
  }

  /// Settings' estimate for every recipe: queues one for each recipe `isMissingMacros` picks,
  /// in one save. Returns how many it queued; the caller runs the queue.
  @discardableResult
  static func requestAllMissing(in context: ModelContext) -> Int {
    let recipes = (try? context.fetch(FetchDescriptor<RecipeRecord>())) ?? []
    let missing = recipes.filter(isMissingMacros)
    guard !missing.isEmpty else { return 0 }
    for recipe in missing { AIJobQueue.enqueueMacros(for: recipe, in: context) }
    AIJobQueue.commit(context)
    return missing.count
  }

  /// Whether no recipe in `recipes` could have an estimate and has no numbers: none missing,
  /// waiting or given up. Settings says so only then.
  static func everyRecipeHasMacros(_ recipes: [RecipeRecord]) -> Bool {
    !recipes.contains { canEstimate($0) && $0.macros == .none }
  }

  /// After the editor saved `recipe` from `draft`: queues the estimate the AI couldn't give
  /// while the cook was editing (out of reach, or too slow), using the ingredients as saved. A
  /// draft that holds an estimate, or numbers the page published or the cook typed, has nothing
  /// waiting. Returns whether one was queued, in which case the caller runs the queue.
  @discardableResult
  static func queueAfterSave(
    of draft: RecipeDraft, saved recipe: RecipeRecord, in context: ModelContext
  ) -> Bool {
    draft.estimateOnSave && requestIfMissing(for: recipe, in: context)
  }

  /// The button: queues an estimate and runs the queue straight away, so the same path serves
  /// whether the AI answers now or the estimate waits. The cook is looking at the button, so a
  /// bad answer is shown as a failure at once instead of waiting for the queue's next attempts.
  static func estimate(
    _ recipe: RecipeRecord, in context: ModelContext, using ai: RecipeAIService
  ) async {
    guard canEstimate(recipe), !keepsOwnNumbers(recipe) else { return }
    AIJobQueue.enqueueMacros(for: recipe, in: context)
    try? context.save()
    await AIQueueRunner.drain(in: context, using: ai.estimator)
    giveUpOnBadAnswer(for: recipe, in: context)
  }

  /// A job left waiting after a bad answer (it has used an attempt and kept the error) is
  /// marked failed, and the recipe stops showing as waiting. One left waiting because the AI
  /// is out of reach has used no attempt, and keeps waiting.
  private static func giveUpOnBadAnswer(for recipe: RecipeRecord, in context: ModelContext) {
    let bad = AIJobQueue.macroJobs(of: recipe).filter {
      $0.status == .waiting && $0.attempts > 0 && $0.lastError != nil
    }
    guard !bad.isEmpty else { return }
    for job in bad { job.status = .failed }
    recipe.macrosPending = false
    AIJobQueue.commit(context)
  }
}
