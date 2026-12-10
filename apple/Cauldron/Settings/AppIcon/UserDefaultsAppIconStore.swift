import CauldronKit
import Foundation

/// Per-device `UserDefaults` storage for the selected app icon.
@MainActor
final class UserDefaultsAppIconStore: AppIconStoring {
  private let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
  }

  var storedIcon: AppIcon {
    get {
      AppIcon.resolve(storedRawValue: defaults.string(forKey: AppIcon.storageKey))
    }
    set {
      if newValue == .defaultIcon {
        defaults.removeObject(forKey: AppIcon.storageKey)
      } else {
        defaults.set(newValue.rawValue, forKey: AppIcon.storageKey)
      }
    }
  }
}
