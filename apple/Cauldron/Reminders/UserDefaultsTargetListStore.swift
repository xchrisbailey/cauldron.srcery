import CauldronKit
import Foundation

/// Persists the chosen Reminders list atomically as JSON under `"remindersTargetList"` in `UserDefaults`.
@MainActor
final class UserDefaultsTargetListStore: RemindersPreferenceStore {
  static let storageKey = "remindersTargetList"
  private let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
  }

  func load() -> RemindersTargetList? {
    guard let data = defaults.data(forKey: Self.storageKey) else { return nil }
    return try? JSONDecoder().decode(RemindersTargetList.self, from: data)
  }

  func save(_ target: RemindersTargetList) {
    guard let data = try? JSONEncoder().encode(target) else { return }
    defaults.set(data, forKey: Self.storageKey)
  }

  func clear() {
    defaults.removeObject(forKey: Self.storageKey)
  }
}
