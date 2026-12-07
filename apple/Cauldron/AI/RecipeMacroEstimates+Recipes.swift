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

  static func state(of recipe: RecipeRecord) -> State {
    if recipe.macrosPending { return .waiting }
    guard canEstimate(recipe), !keepsOwnNumbers(recipe) else { return .hidden }
    guard MacroKey.allCases.contains(where: { recipe.macros[$0] == nil }) else { return .hidden }
    let gaveUp = AIJobQueue.macroJobs(of: recipe).contains { $0.status == .failed }
    return gaveUp ? .failed : .idle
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
    try? context.save()
  }
}
