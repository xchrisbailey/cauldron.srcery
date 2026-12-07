import CauldronKit
import Foundation
import Synchronization

/// In-memory `RemindersStore` test double with deterministic change notifications and suspension hooks.
actor InMemoryRemindersStore: RemindersStore {
  var authorization: RemindersAuthorization
  var requestGrantResult: RemindersAuthorization
  var lists: [RemindersListSummary]
  var nextSaveError: RemindersError?
  var onAddSuspend: (@Sendable () async -> Void)?
  private(set) var recordedWrites: [(listID: String, items: [ReminderPayload])] = []

  private let continuations = Mutex<[UUID: AsyncStream<Void>.Continuation]>([:])

  init(
    authorization: RemindersAuthorization = .notDetermined,
    requestGrantResult: RemindersAuthorization = .authorized,
    lists: [RemindersListSummary] = [],
    nextSaveError: RemindersError? = nil,
    onAddSuspend: (@Sendable () async -> Void)? = nil
  ) {
    self.authorization = authorization
    self.requestGrantResult = requestGrantResult
    self.lists = lists
    self.nextSaveError = nextSaveError
    self.onAddSuspend = onAddSuspend
  }

  func setAuthorization(_ value: RemindersAuthorization) {
    authorization = value
  }

  func setRequestGrantResult(_ value: RemindersAuthorization) {
    requestGrantResult = value
  }

  func setLists(_ value: [RemindersListSummary]) {
    lists = value
  }

  func setNextSaveError(_ value: RemindersError?) {
    nextSaveError = value
  }

  func setOnAddSuspend(_ value: (@Sendable () async -> Void)?) {
    onAddSuspend = value
  }

  func authorizationStatus() async -> RemindersAuthorization {
    authorization
  }

  func requestFullAccess() async -> RemindersAuthorization {
    if authorization == .notDetermined {
      authorization = requestGrantResult
    }
    return authorization
  }

  func writableLists() async -> [RemindersListSummary] {
    guard authorization == .authorized else { return [] }
    return lists.filter(\.isWritable)
  }

  func addReminders(_ payloads: [ReminderPayload], toListID listID: String)
    async throws(RemindersError)
  {
    guard authorization == .authorized else {
      throw .accessDenied
    }
    guard lists.contains(where: { $0.id == listID && $0.isWritable }) else {
      throw .listUnavailable
    }
    if let onAddSuspend {
      await onAddSuspend()
    }
    if let error = nextSaveError {
      nextSaveError = nil
      throw error
    }
    recordedWrites.append((listID: listID, items: payloads))
  }

  nonisolated func changes() -> AsyncStream<Void> {
    let id = UUID()
    let (stream, continuation) = AsyncStream<Void>.makeStream()
    continuations.withLock { $0[id] = continuation }
    continuation.onTermination = { [weak self] _ in
      self?.removeContinuation(id: id)
    }
    return stream
  }

  func emitChange() {
    let active = continuations.withLock { Array($0.values) }
    for continuation in active {
      continuation.yield(())
    }
  }

  private nonisolated func removeContinuation(id: UUID) {
    _ = continuations.withLock { $0.removeValue(forKey: id) }
  }
}
