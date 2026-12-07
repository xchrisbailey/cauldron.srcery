import CauldronKit
import SwiftUI

/// The Magic words switch (#292): off by default, it swaps the everyday words for the spellbook
/// ones (Conjure, Distill, Summon, Brew, Divine, Banish). Like the appearance it is per device,
/// kept in `UserDefaults` rather than `PreferencesRecord`.
enum MagicWords {
  /// The `UserDefaults` key `@AppStorage` reads.
  static let storageKey = "magicWords"

  static func wording(_ on: Bool) -> Wording { on ? .magic : .everyday }

  /// The wording saved on this device, for code outside a view (a window's title).
  static func current(in defaults: UserDefaults = .standard) -> Wording {
    wording(defaults.bool(forKey: storageKey))
  }
}

extension EnvironmentValues {
  /// Which words the copy module's strings use. Views that show a string with a magic form read
  /// it as `copy.text(wording)`.
  @Entry var wording: Wording = .everyday
}

private struct WordingModifier: ViewModifier {
  @AppStorage(MagicWords.storageKey) private var magicWords = false

  func body(content: Content) -> some View {
    content.environment(\.wording, MagicWords.wording(magicWords))
  }
}

extension View {
  /// Passes the device's Magic words choice down as `\.wording`.
  func cauldronWording() -> some View {
    modifier(WordingModifier())
  }
}
