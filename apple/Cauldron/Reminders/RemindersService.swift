import CauldronKit
import Foundation
import Observation

/// Observable state and actions for Apple Reminders list selection and item delivery on this device.
@MainActor
@Observable
final class RemindersService {
  private(set) var authorization: RemindersAuthorization = .notDetermined
  private(set) var writableLists: [RemindersListSummary] = []
  private(set) var groups: [RemindersListGroup] = []
  private(set) var resolution: RemindersListResolution = .unset
  private(set) var savedTarget: RemindersTargetList?

  var showsSourceHeaders: Bool {
    RemindersListRules.showsSourceHeaders(for: groups)
  }

  var resolvedList: RemindersListSummary? {
    guard authorization == .authorized else { return nil }
    if case .resolved(let list, _) = resolution {
      return list
    }
    return nil
  }

  var pickerChoice: RemindersPickerChoice {
    get {
      switch resolution {
      case .unset: .none
      case .missing: .missing
      case .resolved(let list, _): .list(list.id)
      }
    }
    set {
      switch newValue {
      case .none:
        clearDefault()
      case .missing:
        break
      case .list(let listID):
        selectDefault(listID: listID)
      }
    }
  }

  @ObservationIgnored private let store: any RemindersStore
  @ObservationIgnored private let preferences: any RemindersPreferenceStore
  @ObservationIgnored private var observationTask: Task<Void, Never>?
  @ObservationIgnored private var refreshGeneration = 0
  @ObservationIgnored private var appliedGeneration = 0

  init(
    store: any RemindersStore,
    preferences: any RemindersPreferenceStore
  ) {
    self.store = store
    self.preferences = preferences
    self.savedTarget = preferences.load()
  }

  isolated deinit {
    observationTask?.cancel()
  }

  static func forLaunch(mode: CauldronStore.Mode) -> RemindersService {
    switch mode {
    case .synced, .local:
      RemindersService(
        store: LiveRemindersStore(),
        preferences: UserDefaultsTargetListStore()
      )
    case .inMemory, .unavailable:
      inMemory()
    }
  }

  static func inMemory(
    store: InMemoryRemindersStore = InMemoryRemindersStore(),
    preferences: InMemoryTargetListStore = InMemoryTargetListStore()
  ) -> RemindersService {
    RemindersService(store: store, preferences: preferences)
  }

  /// Idempotently observes store changes across scenes until this service is released.
  func startObserving() {
    guard observationTask == nil else { return }
    let changes = store.changes()
    observationTask = Task { [weak self] in
      for await _ in changes {
        guard let self else { break }
        await self.refresh()
      }
    }
  }

  func refresh() async {
    refreshGeneration &+= 1
    let generation = refreshGeneration
    let auth = await store.authorizationStatus()
    let rawLists = auth == .authorized ? await store.writableLists() : []
    guard generation >= appliedGeneration else { return }
    appliedGeneration = generation
    let nextGroups = RemindersListRules.groups(from: rawLists)
    let nextWritableLists = nextGroups.flatMap(\.lists)

    authorization = auth
    groups = nextGroups
    writableLists = nextWritableLists

    guard auth == .authorized else {
      resolution = .unset
      return
    }

    let nextResolution = RemindersListRules.resolve(savedTarget, against: nextWritableLists)
    resolution = nextResolution
    if case .resolved(_, let updatedTarget?) = nextResolution {
      savedTarget = updatedTarget
      preferences.save(updatedTarget)
    }
  }

  @discardableResult
  func requestAccess() async -> RemindersAuthorization {
    _ = await store.requestFullAccess()
    await refresh()
    return authorization
  }

  func selectDefault(listID: String) {
    guard let list = writableLists.first(where: { $0.id == listID }) else { return }
    let target = RemindersTargetList(list)
    savedTarget = target
    preferences.save(target)
    resolution = .resolved(list, updatedTarget: nil)
  }

  func clearDefault() {
    savedTarget = nil
    preferences.clear()
    resolution = .unset
  }

  func addReminders(
    _ payloads: [ReminderPayload],
    toListID listID: String
  ) async throws(RemindersError) {
    try await store.addReminders(payloads, toListID: listID)
  }
}
