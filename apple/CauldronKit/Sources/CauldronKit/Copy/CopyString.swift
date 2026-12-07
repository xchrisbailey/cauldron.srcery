/// How a string speaks. The brand rule is magic verbs with plain nouns: `voice` is for the
/// verbs (Conjure, Distill, Summon, Brew, Divine, Banish) and `plain` for everything else. A voice string has
/// two forms: the everyday one, used by default, and the magic one, which Settings' Magic words
/// switch brings back.
/// Errors, quantities, step controls and the literal part of delete confirmations are always
/// plain, so they have no magic form.
public enum Tone: String, Sendable, Hashable, Codable {
  case voice
  case plain
}

/// Which words the app speaks in. Everyday is the default; magic is the spellbook set.
public enum Wording: String, Sendable, Hashable, CaseIterable {
  case everyday
  case magic
}

/// One user-facing string and its marking. Views read `text(_:)` with the wording the cook
/// chose, for example `Text(Copy.recipes.conjure.text(wording))`; `text` alone is the everyday
/// form. The tone is what a String Catalog comment or a localisation pass will key off later.
public struct CopyString: Sendable, Hashable {
  public let tone: Tone
  /// The everyday form, used unless Magic words is on.
  public let text: String
  /// The spellbook form of a voice string. Plain strings have none.
  public let magic: String?

  public init(tone: Tone, text: String, magic: String? = nil) {
    self.tone = tone
    self.text = text
    self.magic = magic
  }

  /// The string in the chosen wording. A string with no magic form reads the same in both.
  public func text(_ wording: Wording) -> String {
    switch wording {
    case .everyday: text
    case .magic: magic ?? text
    }
  }

  public static func voice(_ everyday: String, magic: String) -> CopyString {
    CopyString(tone: .voice, text: everyday, magic: magic)
  }

  public static func plain(_ text: String) -> CopyString {
    CopyString(tone: .plain, text: text)
  }
}

// Shorthand for the copy structs, which read like the TypeScript table they come from.
func voice(_ everyday: String, magic: String) -> CopyString { .voice(everyday, magic: magic) }
func plain(_ text: String) -> CopyString { .plain(text) }

/// A number the way the web app prints one: no trailing ".0" on whole numbers.
func number(_ value: Double) -> String {
  value == value.rounded() && abs(value) < 1e15 ? String(Int(value)) : String(value)
}
