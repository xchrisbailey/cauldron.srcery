import CauldronKit

/// In-memory `RemindersPreferenceStore` for `.inMemory` mode, previews, and tests.
@MainActor
final class InMemoryTargetListStore: RemindersPreferenceStore {
  private var stored: RemindersTargetList?

  init(initial: RemindersTargetList? = nil) {
    self.stored = initial
  }

  func load() -> RemindersTargetList? { stored }
  func save(_ target: RemindersTargetList) { stored = target }
  func clear() { stored = nil }
}
