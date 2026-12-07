import CauldronKit

/// Seam over Apple Reminders so tests and previews use `InMemoryRemindersStore` without EventKit or TCC prompts.
protocol RemindersStore: Sendable {
  func authorizationStatus() async -> RemindersAuthorization
  func requestFullAccess() async -> RemindersAuthorization
  func writableLists() async -> [RemindersListSummary]
  func addReminders(_ payloads: [ReminderPayload], toListID listID: String)
    async throws(RemindersError)
  func changes() -> AsyncStream<Void>
}
