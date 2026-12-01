import Bedrock
import CauldronKit
import SwiftUI

/// Which appearance the app wears: Light (the default on a fresh install), Dark, or Follow
/// system. It is a per-device setting kept in `UserDefaults`, not in `PreferencesRecord`,
/// because a phone and a Mac shouldn't have to agree.
enum AppearanceChoice: String, CaseIterable, Identifiable, Sendable {
  case light
  case dark
  case system

  /// The `UserDefaults` key `@AppStorage` reads.
  static let storageKey = "appearance"

  /// What a fresh install wears.
  static let standard = AppearanceChoice.light

  var id: Self { self }

  /// What to force on the window, or nil to follow the device.
  var colorScheme: ColorScheme? {
    switch self {
    case .light: .light
    case .dark: .dark
    case .system: nil
    }
  }

  var label: CopyString {
    switch self {
    case .light: Copy.settings.appearance.light
    case .dark: Copy.settings.appearance.dark
    case .system: Copy.settings.appearance.system
    }
  }

  /// Rewrites a choice saved under the Catppuccin names: Latte was the light theme and Mocha the
  /// dark one. "system" keeps its value. Safe to run at every launch.
  static func migrateStoredValue(in defaults: UserDefaults = .standard) {
    let renamed = ["latte": AppearanceChoice.light, "mocha": .dark]
    guard let stored = defaults.string(forKey: storageKey), let choice = renamed[stored] else {
      return
    }
    defaults.set(choice.rawValue, forKey: storageKey)
  }
}

private struct AppearanceModifier: ViewModifier {
  @AppStorage(AppearanceChoice.storageKey) private var choice = AppearanceChoice.standard

  func body(content: Content) -> some View {
    content
      .preferredColorScheme(uiTestColorScheme ?? choice.colorScheme)
      // Bedrock's Geist set: the bundled files, registered at launch by `Brand.Fonts`.
      .bedrockFontSet(.geist)
      .tint(Colors.primary)
      .cauldronWording()
  }

  private var uiTestColorScheme: ColorScheme? {
    #if DEBUG
      guard CauldronStore.launchMode == .inMemory else { return nil }
      return switch ProcessInfo.processInfo.environment["CAULDRON_UI_TEST_APPEARANCE"] {
      case "light": .light
      case "dark": .dark
      default: nil
      }
    #else
      return nil
    #endif
  }
}

extension View {
  /// Applies the chosen appearance, Bedrock's Geist font set and the primary tint. Put it on the root of every window.
  func cauldronAppearance() -> some View {
    modifier(AppearanceModifier())
  }
}
