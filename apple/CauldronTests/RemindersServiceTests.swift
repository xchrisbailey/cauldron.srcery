import CauldronKit
import EventKit
import Foundation
import Synchronization
import Testing

@testable import Cauldron

@MainActor
@Suite("Reminders service")
struct RemindersServiceTests {
  private func list(
    id: String,
    title: String,
    sourceID: String = "icloud",
    sourceTitle: String = "iCloud",
    isDefaultSource: Bool = true,
    isWritable: Bool = true
  ) -> RemindersListSummary {
    RemindersListSummary(
      id: id,
      title: title,
      sourceID: sourceID,
      sourceTitle: sourceTitle,
      isDefaultSource: isDefaultSource,
      isWritable: isWritable
    )
  }

  private func isolatedDefaults() throws -> (defaults: UserDefaults, cleanup: () -> Void) {
    let suite = "RemindersServiceTests-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    return (defaults, { defaults.removePersistentDomain(forName: suite) })
  }

  private func waitUntil(
    timeout: Duration = .seconds(2),
    _ condition: @MainActor () -> Bool
  ) async {
    let clock = ContinuousClock()
    let deadline = clock.now + timeout
    while !condition(), clock.now < deadline {
      await Task.yield()
      try? await Task.sleep(for: .milliseconds(10))
    }
  }

  @Test func refreshDoesNotRequestAccessAutomaticallyAndExplicitRequestLoadsLists() async {
    let groceries = list(id: "g1", title: "Groceries")
    let store = InMemoryRemindersStore(
      authorization: .notDetermined,
      requestGrantResult: .authorized,
      lists: [groceries]
    )
    let service = RemindersService(store: store, preferences: InMemoryTargetListStore())

    await service.refresh()
    #expect(service.authorization == .notDetermined)
    #expect(service.writableLists.isEmpty)
    #expect(service.groups.isEmpty)
    #expect(service.resolution == .unset)

    let result = await service.requestAccess()
    #expect(result == .authorized)
    #expect(service.authorization == .authorized)
    #expect(service.writableLists == [groceries])
    #expect(service.groups.count == 1)
    #expect(!service.showsSourceHeaders)
    #expect(service.resolution == .unset)
  }

  @Test func deniedRestrictedAndEmptyListStatesLeaveNoWritableLists() async {
    for auth in [RemindersAuthorization.denied, .restricted] {
      let store = InMemoryRemindersStore(
        authorization: auth,
        lists: [list(id: "g1", title: "Groceries")]
      )
      let service = RemindersService(
        store: store,
        preferences: InMemoryTargetListStore(
          initial: RemindersTargetList(
            calendarIdentifier: "g1", title: "Groceries", sourceTitle: "iCloud")
        )
      )
      await service.refresh()
      #expect(service.authorization == auth)
      #expect(service.writableLists.isEmpty)
      #expect(service.groups.isEmpty)
      #expect(service.savedTarget?.calendarIdentifier == "g1")
    }

    let readOnlyOnly = InMemoryRemindersStore(
      authorization: .authorized,
      lists: [list(id: "ro", title: "Holidays", isWritable: false)]
    )
    let emptyService = RemindersService(store: readOnlyOnly, preferences: InMemoryTargetListStore())
    await emptyService.refresh()
    #expect(emptyService.authorization == .authorized)
    #expect(emptyService.writableLists.isEmpty)
    #expect(emptyService.groups.isEmpty)
  }

  @Test func userDefaultsTargetListStorePersistsAtomicallyAsJSONUnderExpectedKey() throws {
    let (defaults, cleanup) = try isolatedDefaults()
    defer { cleanup() }

    let store = UserDefaultsTargetListStore(defaults: defaults)
    #expect(UserDefaultsTargetListStore.storageKey == "remindersTargetList")
    #expect(store.load() == nil)

    let target = RemindersTargetList(
      calendarIdentifier: "cal-1",
      title: "Groceries",
      sourceTitle: "iCloud"
    )
    store.save(target)

    let rawData = try #require(defaults.data(forKey: "remindersTargetList"))
    let decoded = try JSONDecoder().decode(RemindersTargetList.self, from: rawData)
    #expect(decoded == target)
    #expect(UserDefaultsTargetListStore(defaults: defaults).load() == target)

    store.clear()
    #expect(defaults.data(forKey: "remindersTargetList") == nil)
    #expect(store.load() == nil)

    defaults.set(Data("corrupt".utf8), forKey: "remindersTargetList")
    #expect(store.load() == nil)
  }

  @Test func selectingClearingAndPickerChoiceFromMissingWorkCleanly() async {
    let groceries = list(id: "g1", title: "Groceries")
    let market = list(id: "g2", title: "Market")
    let store = InMemoryRemindersStore(authorization: .authorized, lists: [groceries, market])
    let prefs = InMemoryTargetListStore(
      initial: RemindersTargetList(
        calendarIdentifier: "deleted", title: "Old List", sourceTitle: "iCloud")
    )
    let service = RemindersService(store: store, preferences: prefs)

    await service.refresh()
    #expect(service.resolution == .missing(fallbackTitle: "Old List"))
    #expect(service.pickerChoice == .missing)

    // Selecting None from .missing clears saved target and resolution.
    service.pickerChoice = .none
    #expect(service.savedTarget == nil)
    #expect(prefs.load() == nil)
    #expect(service.resolution == .unset)
    #expect(service.pickerChoice == .none)

    // Selecting a list saves target and updates resolution.
    service.pickerChoice = .list("g2")
    #expect(service.savedTarget == RemindersTargetList(market))
    #expect(prefs.load() == RemindersTargetList(market))
    #expect(service.resolution == .resolved(market, updatedTarget: nil))
    #expect(service.pickerChoice == .list("g2"))

    // .missing tag assignment is a safe no-op.
    service.pickerChoice = .missing
    #expect(service.savedTarget == RemindersTargetList(market))
  }

  @Test func refreshSyncsRenamedTargetAndHealsReplacedID() async {
    let renamed = list(id: "g1", title: "Supermarket", sourceID: "ic", sourceTitle: "Personal")
    let store = InMemoryRemindersStore(authorization: .authorized, lists: [renamed])
    let prefs = InMemoryTargetListStore(
      initial: RemindersTargetList(
        calendarIdentifier: "g1", title: "Groceries", sourceTitle: "iCloud")
    )
    let service = RemindersService(store: store, preferences: prefs)

    await service.refresh()
    let expectedUpdated = RemindersTargetList(renamed)
    #expect(service.resolution == .resolved(renamed, updatedTarget: expectedUpdated))
    #expect(service.savedTarget == expectedUpdated)
    #expect(prefs.load() == expectedUpdated)

    // Simulate full re-sync replacing calendarIdentifier while keeping (title, sourceTitle).
    let healed = list(
      id: "g1-resynced", title: "Supermarket", sourceID: "ic", sourceTitle: "Personal")
    await store.setLists([healed])
    await service.refresh()
    let expectedHealed = RemindersTargetList(healed)
    #expect(service.resolution == .resolved(healed, updatedTarget: expectedHealed))
    #expect(service.savedTarget == expectedHealed)
    #expect(prefs.load() == expectedHealed)
  }

  @Test func startObservingIsIdempotentAndRefreshesWhenStoreChanges() async {
    let initial = list(id: "g1", title: "Groceries")
    let store = InMemoryRemindersStore(authorization: .authorized, lists: [initial])
    let service = RemindersService(store: store, preferences: InMemoryTargetListStore())

    service.startObserving()
    service.startObserving()
    await service.refresh()
    #expect(service.writableLists == [initial])

    let added = list(
      id: "w1",
      title: "Work Shopping",
      sourceID: "work",
      sourceTitle: "Work",
      isDefaultSource: false
    )
    await store.setLists([initial, added])
    await store.emitChange()

    await waitUntil { service.writableLists.count == 2 }
    #expect(service.showsSourceHeaders)
    #expect(service.writableLists == [initial, added])
  }

  @Test func storeChangesAcrossRevocationAndRecoveryKeepSavedTargetAndResolveAgain() async {
    let groceries = list(id: "g1", title: "Groceries")
    let store = InMemoryRemindersStore(authorization: .authorized, lists: [groceries])
    let prefs = InMemoryTargetListStore(initial: RemindersTargetList(groceries))
    let service = RemindersService(store: store, preferences: prefs)
    service.startObserving()
    await service.refresh()
    #expect(service.resolvedList == groceries)

    await store.setAuthorization(.denied)
    await store.emitChange()
    await waitUntil { service.authorization == .denied }
    #expect(service.resolvedList == nil)
    #expect(service.savedTarget == RemindersTargetList(groceries))
    #expect(prefs.load() == RemindersTargetList(groceries))

    await store.setAuthorization(.authorized)
    await store.emitChange()
    await waitUntil { service.authorization == .authorized && service.resolvedList == groceries }
    #expect(service.resolvedList == groceries)
    #expect(service.savedTarget == RemindersTargetList(groceries))
  }

  @Test func addRemindersEnforcesAccessDeniedBeforeListUnavailableAndHandlesSaveErrors() async {
    let readOnly = list(id: "ro", title: "Read Only", isWritable: false)
    let writable = list(id: "g1", title: "Groceries", isWritable: true)
    let store = InMemoryRemindersStore(
      authorization: .denied,
      lists: [readOnly, writable]
    )
    let service = RemindersService(store: store, preferences: InMemoryTargetListStore())
    let items = [ReminderPayload(title: "Flour", notes: "2 cups — Bread")]

    // Access denied takes precedence even when listID is missing or read-only.
    do {
      try await service.addReminders(items, toListID: "missing")
      Issue.record("Expected .accessDenied")
    } catch {
      #expect(error == .accessDenied)
    }
    do {
      try await service.addReminders(items, toListID: readOnly.id)
      Issue.record("Expected .accessDenied")
    } catch {
      #expect(error == .accessDenied)
    }

    // Authorized checks list existence and writability.
    await store.setAuthorization(.authorized)
    do {
      try await service.addReminders(items, toListID: "missing")
      Issue.record("Expected .listUnavailable for missing list")
    } catch {
      #expect(error == .listUnavailable)
    }
    do {
      try await service.addReminders(items, toListID: readOnly.id)
      Issue.record("Expected .listUnavailable for read-only list")
    } catch {
      #expect(error == .listUnavailable)
    }

    // Next save error surfaces .saveFailed once, then subsequent write succeeds.
    await store.setNextSaveError(.saveFailed)
    do {
      try await service.addReminders(items, toListID: writable.id)
      Issue.record("Expected .saveFailed")
    } catch {
      #expect(error == .saveFailed)
    }

    do {
      try await service.addReminders(items, toListID: writable.id)
    } catch {
      Issue.record("Unexpected error: \(error)")
    }
    let writes = await store.recordedWrites
    #expect(writes.count == 1)
    #expect(writes[0].listID == writable.id)
    #expect(writes[0].items == items)
  }

  @Test func liveAuthorizationMappingHandlesEveryEKAuthorizationStatus() {
    #expect(LiveRemindersStore.mapAuthorization(.fullAccess) == .authorized)
    #expect(LiveRemindersStore.mapAuthorization(.notDetermined) == .notDetermined)
    #expect(LiveRemindersStore.mapAuthorization(.denied) == .denied)
    #expect(LiveRemindersStore.mapAuthorization(.restricted) == .restricted)
    #expect(LiveRemindersStore.mapAuthorization(.writeOnly) == .denied)
  }

  @Test func inMemoryStoreSupportsAddSuspensionHookAndInMemoryLaunchMode() async throws {
    let groceries = list(id: "g1", title: "Groceries")
    let store = InMemoryRemindersStore(authorization: .authorized, lists: [groceries])
    let enteredState = Mutex<(entered: Bool, waiter: CheckedContinuation<Void, Never>?)>(
      (false, nil)
    )
    let gateState = Mutex<(released: Bool, waiter: CheckedContinuation<Void, Never>?)>(
      (false, nil)
    )

    await store.setOnAddSuspend {
      let waiter = enteredState.withLock { state -> CheckedContinuation<Void, Never>? in
        state.entered = true
        let continuation = state.waiter
        state.waiter = nil
        return continuation
      }
      waiter?.resume()
      await withCheckedContinuation { continuation in
        let shouldResume = gateState.withLock { state -> Bool in
          if state.released {
            return true
          }
          state.waiter = continuation
          return false
        }
        if shouldResume {
          continuation.resume()
        }
      }
    }

    let service = RemindersService(store: store, preferences: InMemoryTargetListStore())
    let payload = [ReminderPayload(title: "Salt", notes: "1 tsp — Soup")]
    let writeTask = Task {
      try await service.addReminders(payload, toListID: groceries.id)
    }

    await withCheckedContinuation { continuation in
      let alreadyEntered = enteredState.withLock { state -> Bool in
        if state.entered {
          return true
        }
        state.waiter = continuation
        return false
      }
      if alreadyEntered {
        continuation.resume()
      }
    }

    let writesBeforeResume = await store.recordedWrites
    #expect(writesBeforeResume.isEmpty)

    let pendingGate = gateState.withLock { state -> CheckedContinuation<Void, Never>? in
      state.released = true
      let continuation = state.waiter
      state.waiter = nil
      return continuation
    }
    pendingGate?.resume()

    try await writeTask.value
    let writesAfterResume = await store.recordedWrites
    #expect(writesAfterResume.count == 1)
    #expect(writesAfterResume[0].items == payload)

    let launched = RemindersService.forLaunch(mode: .inMemory)
    await launched.refresh()
    #expect(launched.authorization == .notDetermined)
    #expect(launched.savedTarget == nil)
  }
}
