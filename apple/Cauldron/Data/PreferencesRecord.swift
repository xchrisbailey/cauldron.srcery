import CauldronKit
import Foundation
import SwiftData

/// Choices that should follow the cook to every device. There is one; see `Deduplication`.
@Model
final class PreferencesRecord {
  var id: UUID = UUID()
  /// Retired with the Week (#282): kept so the field still syncs, never read.
  var weekStartsOnRaw: Int = 1
  var unitSystemRaw: String = UnitSystemChoice.asWritten.rawValue
  var createdAt: Date = Date.now
  var updatedAt: Date = Date.now

  init() {}

  var unitSystem: UnitSystemChoice {
    get { UnitSystemChoice(rawValue: unitSystemRaw) ?? .asWritten }
    set { unitSystemRaw = newValue.rawValue }
  }
}
