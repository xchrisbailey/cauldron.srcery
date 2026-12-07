import CauldronKit

/// Device-local storage seam for the chosen Reminders list.
@MainActor
protocol RemindersPreferenceStore: Sendable {
  func load() -> RemindersTargetList?
  func save(_ target: RemindersTargetList)
  func clear()
}
