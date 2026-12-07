import CauldronKit
import EventKit
import Foundation

/// Live EventKit-backed Reminders store owning a single long-lived `EKEventStore`.
actor LiveRemindersStore: RemindersStore {
  struct Hooks: Sendable {
    let authorizationStatus: @Sendable () -> EKAuthorizationStatus
    let requestFullAccess: (@Sendable () async throws -> Bool)?
    let resetStore: (@Sendable () -> Void)?
    let writableLists: (@Sendable () -> [RemindersListSummary])?
    let addReminders: (@Sendable ([ReminderPayload], String) throws(RemindersError) -> Void)?

    init(
      authorizationStatus: @escaping @Sendable () -> EKAuthorizationStatus,
      requestFullAccess: (@Sendable () async throws -> Bool)? = nil,
      resetStore: (@Sendable () -> Void)? = nil,
      writableLists: (@Sendable () -> [RemindersListSummary])? = nil,
      addReminders: (@Sendable ([ReminderPayload], String) throws(RemindersError) -> Void)? = nil
    ) {
      self.authorizationStatus = authorizationStatus
      self.requestFullAccess = requestFullAccess
      self.resetStore = resetStore
      self.writableLists = writableLists
      self.addReminders = addReminders
    }
  }

  private var store: EKEventStore?
  private let hooks: Hooks?
  private var lastAuthorizationStatus: EKAuthorizationStatus?

  init(hooks: Hooks? = nil) {
    self.hooks = hooks
  }

  func authorizationStatus() async -> RemindersAuthorization {
    Self.mapAuthorization(currentAuthorizationStatus())
  }

  func requestFullAccess() async -> RemindersAuthorization {
    var didReset = false
    do {
      let granted: Bool
      if let hooks {
        if let request = hooks.requestFullAccess {
          granted = try await request()
        } else {
          granted = false
        }
      } else {
        granted = try await eventStore().requestFullAccessToReminders()
      }
      if granted {
        // Refresh the calendar cache immediately after TCC permission flips on.
        resetStoreCache()
        didReset = true
      }
    } catch {
      // The status query below reflects the current TCC state.
    }
    let status = hooks?.authorizationStatus() ?? EKEventStore.authorizationStatus(for: .reminder)
    if !didReset, Self.shouldResetStore(from: lastAuthorizationStatus, to: status) {
      resetStoreCache()
    }
    lastAuthorizationStatus = status
    return Self.mapAuthorization(status)
  }

  func writableLists() async -> [RemindersListSummary] {
    guard currentAuthorizationStatus() == .fullAccess else {
      return []
    }
    if let hooks {
      return hooks.writableLists?() ?? []
    }
    let store = eventStore()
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
    guard currentAuthorizationStatus() == .fullAccess else {
      throw .accessDenied
    }
    if let hooks {
      if let addReminders = hooks.addReminders {
        try addReminders(payloads, listID)
      }
      return
    }
    let store = eventStore()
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
      resetStoreCache()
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

  private func eventStore() -> EKEventStore {
    if let store { return store }
    let created = EKEventStore()
    store = created
    return created
  }

  private func resetStoreCache() {
    if let hooks {
      hooks.resetStore?()
    } else {
      eventStore().reset()
    }
  }

  private func currentAuthorizationStatus() -> EKAuthorizationStatus {
    let status = hooks?.authorizationStatus() ?? EKEventStore.authorizationStatus(for: .reminder)
    if Self.shouldResetStore(from: lastAuthorizationStatus, to: status) {
      resetStoreCache()
    }
    lastAuthorizationStatus = status
    return status
  }

  static func shouldResetStore(
    from previous: EKAuthorizationStatus?,
    to current: EKAuthorizationStatus
  ) -> Bool {
    guard let previous else { return false }
    return previous != .fullAccess && current == .fullAccess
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
