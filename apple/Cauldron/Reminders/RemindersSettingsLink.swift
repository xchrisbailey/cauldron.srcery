import CauldronKit
import Foundation
#if canImport(UIKit)
  import UIKit
#endif

/// Platform-specific copy and Privacy Settings URL for the Reminders denied state.
enum RemindersSettingsLink {
  static var deniedMessage: CopyString {
    #if os(iOS)
      Copy.reminders.settings.deniedPhone
    #else
      Copy.reminders.settings.deniedMac
    #endif
  }

  static var openSettingsLabel: CopyString {
    #if os(iOS)
      Copy.reminders.settings.openSettingsPhone
    #else
      Copy.reminders.settings.openSettingsMac
    #endif
  }

  static var settingsURL: URL? {
    #if os(iOS)
      URL(string: UIApplication.openSettingsURLString)
    #else
      URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders")
    #endif
  }
}
