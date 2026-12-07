import CauldronKit
import EventKit
import Foundation

/// Live EventKit-backed Reminders store owning a single long-lived `EKEventStore`.
actor LiveRemindersStore: RemindersStore {
  private let store = EKEventStore()

  func authorizationStatus() async -> RemindersAuthorization {
    Self.mapAuthorization(EKEventStore.authorizationStatus(for: .reminder))
  }

  func requestFullAccess() async -> RemindersAuthorization {
    do {
      let granted = try await store.requestFullAccessToReminders()
      if granted {
        // Refresh the calendar cache immediately after TCC permission flips on.
        store.reset()
      }
    } catch {
      // The status query below reflects the current TCC state.
    }
    return Self.mapAuthorization(EKEventStore.authorizationStatus(for: .reminder))
  }

  func writableLists() async -> [RemindersListSummary] {
    guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else {
      return []
    }
    let defaultSourceID = store.defaultCalendarForNewReminders()?.source?.sourceIdentifier
    return store.calendars(for: .reminder).compactMap { calendar in
      guard calendar.allowsContentModifications else { return nil }
      let sourceID = calendar.source?.sourceIdentifier ?? ""
      let sourceTitle = calendar.source?.title ?? ""
      return RemindersListSummary(
        id: calendar.calendarIdentifier,
        title: calendar.title,
        sourceID: sourceID,
        sourceTitle: sourceTitle,
        isDefaultSource: defaultSourceID != nil && sourceID == defaultSourceID,
        isWritable: calendar.allowsContentModifications
      )
    }
  }

  func addReminders(_ payloads: [ReminderPayload], toListID listID: String)
    async throws(RemindersError)
  {
    guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else {
      throw .accessDenied
    }
    guard let calendar = store.calendar(withIdentifier: listID),
      calendar.allowsContentModifications
    else {
      throw .listUnavailable
    }
    guard !payloads.isEmpty else { return }
    do {
      for payload in payloads {
        let reminder = EKReminder(eventStore: store)
        reminder.title = payload.title
        reminder.notes = payload.notes.isEmpty ? nil : payload.notes
        reminder.calendar = calendar
        try store.save(reminder, commit: false)
      }
      try store.commit()
    } catch {
      store.reset()
      throw .saveFailed
    }
  }

  nonisolated func changes() -> AsyncStream<Void> {
    AsyncStream { continuation in
      let task = Task {
        for await _ in NotificationCenter.default.notifications(named: .EKEventStoreChanged) {
          continuation.yield(())
        }
        continuation.finish()
      }
      continuation.onTermination = { _ in
        task.cancel()
      }
    }
  }

  static func mapAuthorization(_ status: EKAuthorizationStatus) -> RemindersAuthorization {
    switch status {
    case .fullAccess: .authorized
    case .notDetermined: .notDetermined
    case .denied: .denied
    case .restricted: .restricted
    case .writeOnly: .denied
    @unknown default: .denied
    }
  }
}
