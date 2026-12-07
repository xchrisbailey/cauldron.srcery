import Foundation
import SwiftData

/// A macro estimate waiting for the cloud model. Estimates are never guessed on the device, so
/// the job stays here until the model is reachable again (decision 40).
///
/// The stored properties are exactly those 0.4.x kept registered while the model was retired
/// (decision 36), so the schema is unchanged. Only `recipeMacros` jobs run; a `mealEstimate`
/// job left by the retired Tracker, and its `diaryEntry`, are never read, changed or deleted.
@Model
final class AIJobRecord {
  var id: UUID = UUID()
  var kindRaw: String = "recipeMacros"
  var statusRaw: String = "waiting"
  /// The meal as described, for a retired `mealEstimate`.
  var input: String?
  var attempts: Int = 0
  var lastError: String?
  var createdAt: Date = Date.now
  var updatedAt: Date = Date.now
  var recipe: RecipeRecord?
  var diaryEntry: DiaryEntryRecord?

  init() {}

  init(kind: AIJobKind) {
    self.kindRaw = kind.rawValue
  }

  /// Nil for a kind this build doesn't know, which the queue leaves alone.
  var kind: AIJobKind? { AIJobKind(rawValue: kindRaw) }

  var status: AIJobStatus {
    get { AIJobStatus(rawValue: statusRaw) ?? .waiting }
    set { statusRaw = newValue.rawValue }
  }
}

enum AIJobKind: String, CaseIterable, Sendable {
  /// Per-serving macros for `recipe`, from its ingredients.
  case recipeMacros
  /// Macros for a meal described in the retired Tracker's diary. Kept so those rows still read
  /// as what they are; the queue never runs them.
  case mealEstimate
}

enum AIJobStatus: String, CaseIterable, Sendable {
  case waiting
  case running
  case failed
}
