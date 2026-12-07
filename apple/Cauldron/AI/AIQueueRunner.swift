import CauldronImports
import CauldronKit
import Foundation
import SwiftData

/// Where the app starts the macro estimate queue: when it comes forward, when the network
/// returns, when a key is saved and when the provider changes.
@MainActor
enum AIQueueRunner {
  @discardableResult
  static func drain(in context: ModelContext, using ai: any RecipeAI) async -> Int {
    await AIJobQueue.drain(in: context, using: ai)
  }

  /// Starts a drain the caller doesn't wait for. It runs in a task of its own, so the screen
  /// or scene that asked going away, or the app going inactive, doesn't cancel a request that
  /// is on its way (and paid for).
  @discardableResult
  static func start(in context: ModelContext, using ai: any RecipeAI) -> Task<Int, Never> {
    Task { await drain(in: context, using: ai) }
  }

  /// Switches the AI to `provider` at once, then runs the queue: estimates that waited on the
  /// last provider's key or quota may be able to run on this one. Returns the drain, for a
  /// caller that wants to wait for it.
  @discardableResult
  static func switchProvider(
    to provider: AIProvider, in context: ModelContext, ai: RecipeAIService
  ) -> Task<Int, Never> {
    ai.select(provider)
    return start(in: context, using: ai.estimator)
  }

  /// Saves `key` for the chosen provider, then runs the queue: whatever was waiting for a key
  /// can run now. Nil when the Keychain refused it, which the service reports itself.
  @discardableResult
  static func saveKey(
    _ key: String, in context: ModelContext, ai: RecipeAIService
  ) -> Task<Int, Never>? {
    guard ai.saveKey(key) else { return nil }
    return start(in: context, using: ai.estimator)
  }
}
