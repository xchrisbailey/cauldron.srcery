import CauldronKit
import SwiftData
import SwiftUI
import Testing

@testable import Cauldron
@testable import CauldronImports

@MainActor
@Suite("App shell")
struct AppShellTests {
  @Test func theOneSectionComesWithItsCopy() {
    #expect(AppDestination.sections == [.recipes])
    #expect(AppDestination.sections.map(\.title.text) == ["Recipes"])
    #expect(AppDestination.settings.title.text == "Settings")
  }

  @Test func everyDestinationHasATitleAndAnIcon() {
    for destination in AppDestination.allCases {
      #expect(!destination.title.text.isEmpty, "\(destination)")
      #expect(!destination.systemImage.isEmpty, "\(destination)")
    }
    #expect(Set(AppDestination.allCases.map(\.systemImage)).count == AppDestination.allCases.count)
  }

  @Test func theSectionOpensOnItsEmptyStateFromTheCopyModule() {
    #expect(Copy.recipes.empty.text.hasPrefix("No recipes yet"))
  }

  @Test func everyDestinationRendersInBothAppearances() throws {
    let sync = SyncStatusModel(account: FakeICloudAccount(.synced))
    let container = try CauldronStore.container(.inMemory)
    for destination in AppDestination.allCases {
      for scheme in [ColorScheme.light, .dark] {
        let view = AppDestinationView(destination: destination)
          .environment(sync)
          .environment(RecipeAIService.offline())
          .modelContainer(container)
          .environment(\.colorScheme, scheme)
          .frame(width: 390, height: 800)
        let renderer = ImageRenderer(content: view)
        #expect(renderer.cgImage != nil, "\(destination) in \(scheme)")
      }
    }
  }

  @Test func theShellRenders() throws {
    let sync = SyncStatusModel(account: FakeICloudAccount(.signedOut))
    let container = try CauldronStore.container(.inMemory)
    let shell = AppShell()
      .environment(sync)
      .environment(RecipeAIService.offline())
      .modelContainer(container)
      .frame(width: 390, height: 800)
    let renderer = ImageRenderer(content: shell)
    #expect(renderer.cgImage != nil)
  }
}

@MainActor
@Suite("Appearance")
struct AppearanceTests {
  @Test func lightIsLightDarkIsDarkAndSystemFollowsTheDevice() {
    #expect(AppearanceChoice.light.colorScheme == .light)
    #expect(AppearanceChoice.dark.colorScheme == .dark)
    #expect(AppearanceChoice.system.colorScheme == nil)
  }

  @Test func aFreshInstallIsLight() {
    #expect(AppearanceChoice.standard == .light)
  }

  @Test func theChoicesAreLabelledFromTheCopyModule() {
    #expect(AppearanceChoice.allCases.map(\.label.text) == ["Light", "Dark", "Follow system"])
  }

  @Test(arguments: [("latte", "light"), ("mocha", "dark"), ("system", "system")])
  func aCatppuccinChoiceIsCarriedOver(_ stored: String, _ expected: String) throws {
    let suite = "AppearanceTests-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set(stored, forKey: AppearanceChoice.storageKey)
    AppearanceChoice.migrateStoredValue(in: defaults)
    #expect(defaults.string(forKey: AppearanceChoice.storageKey) == expected)
  }

  @Test func nothingStoredStaysUnsetSoTheDefaultApplies() throws {
    let suite = "AppearanceTests-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    AppearanceChoice.migrateStoredValue(in: defaults)
    #expect(defaults.string(forKey: AppearanceChoice.storageKey) == nil)
  }

  @Test func theChoiceIsKeptOnTheDeviceNotInPreferences() throws {
    let suite = "AppearanceTests-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set(AppearanceChoice.dark.rawValue, forKey: AppearanceChoice.storageKey)
    #expect(
      AppearanceChoice(rawValue: defaults.string(forKey: AppearanceChoice.storageKey) ?? "")
        == .dark)
    // An unknown stored value is not a choice; `@AppStorage` falls back to its default.
    #expect(AppearanceChoice(rawValue: "sepia") == nil)
    let preferences = Mirror(reflecting: PreferencesRecord()).children.compactMap(\.label)
    #expect(!preferences.contains { $0.lowercased().contains("appearance") })
  }
}

@MainActor
@Suite("iCloud status")
struct ICloudStatusTests {
  @Test func eachStateHasItsOwnPlainMessage() {
    let states: [ICloudStatus] = [.checking, .notSetUp, .synced, .signedOut, .full, .unavailable]
    #expect(Set(states.map(\.message.text)).count == states.count)
    #expect(states.allSatisfy { $0.message.tone == .plain })
  }

  @Test func signedOutAndFullSayTheDataIsSafeOnTheDevice() {
    for status in [ICloudStatus.signedOut, .full, .notSetUp, .unavailable] {
      #expect(status.message.text.contains("saved on this device"), "\(status)")
    }
  }

  @Test func onlySignedOutAndFullAreRaisedOutsideSettings() {
    #expect(ICloudStatus.signedOut.needsAttention)
    #expect(ICloudStatus.full.needsAttention)
    for status in [ICloudStatus.checking, .notSetUp, .synced, .unavailable] {
      #expect(!status.needsAttention, "\(status)")
    }
  }

  @Test func aFullQuotaOutranksAnAccountButNoAccountComesFirst() {
    #expect(ICloudStatus.resolve(hasAccount: true, quotaExceeded: false) == .synced)
    #expect(ICloudStatus.resolve(hasAccount: true, quotaExceeded: true) == .full)
    #expect(ICloudStatus.resolve(hasAccount: false, quotaExceeded: false) == .signedOut)
    #expect(ICloudStatus.resolve(hasAccount: false, quotaExceeded: true) == .signedOut)
  }

  @Test func theModelStartsCheckingThenShowsWhatTheAccountReports() async {
    let account = FakeICloudAccount(.signedOut)
    let model = SyncStatusModel(account: account)
    #expect(model.status == .checking)
    let running = Task { await model.run() }
    await settle { model.status == .signedOut }
    #expect(model.status == .signedOut)
    running.cancel()
  }

  @Test func theModelFollowsChangesWhileRunning() async {
    let account = FakeICloudAccount(.synced)
    let model = SyncStatusModel(account: account)
    let running = Task { await model.run() }
    await settle { model.status == .synced }

    account.send(.full)
    await settle { model.status == .full }
    #expect(model.status == .full)

    account.send(.synced)
    await settle { model.status == .synced }
    #expect(model.status == .synced)
    running.cancel()
  }

  @Test func aBuildWithoutTheEntitlementReportsNotSetUpWithoutTouchingCloudKit() async {
    for mode in [CauldronStore.Mode.local, .inMemory] {
      let account = LiveICloudAccount(mode: mode)
      #expect(await account.status() == .notSetUp)
      var updates = 0
      for await _ in account.changes() { updates += 1 }
      #expect(updates == 0)
    }
  }

  /// Waits for `condition`, giving the model's task a chance to run, for up to two seconds.
  private func settle(_ condition: @MainActor () -> Bool) async {
    for _ in 0..<200 where !condition() {
      try? await Task.sleep(for: .milliseconds(10))
    }
  }
}

@MainActor
@Suite("Launch tidy")
struct LaunchTidyTests {
  private func duplicatePreferences(in context: ModelContext, age: TimeInterval) throws {
    for _ in 0..<2 {
      let row = PreferencesRecord()
      row.updatedAt = Date.now.addingTimeInterval(-age)
      context.insert(row)
    }
    try context.save()
  }

  @Test func leavesTheStoreAloneUnderTest() throws {
    let context = ModelContext(try CauldronStore.container(.inMemory))
    try duplicatePreferences(in: context, age: Deduplication.grace * 2)
    #expect(CauldronStore.tidyAtLaunch(context, mode: .inMemory) == 0)
    #expect(try context.fetchCount(FetchDescriptor<PreferencesRecord>()) == 2)
  }

  @Test func removesSettledDuplicatesOnARealLaunch() throws {
    let context = ModelContext(try CauldronStore.container(.inMemory))
    try duplicatePreferences(in: context, age: Deduplication.grace * 2)
    #expect(CauldronStore.tidyAtLaunch(context, mode: .local) == 1)
    #expect(try context.fetchCount(FetchDescriptor<PreferencesRecord>()) == 1)
  }

  @Test func keepsRecentDuplicates() throws {
    let context = ModelContext(try CauldronStore.container(.inMemory))
    try duplicatePreferences(in: context, age: 60)
    #expect(CauldronStore.tidyAtLaunch(context, mode: .local) == 0)
    #expect(try context.fetchCount(FetchDescriptor<PreferencesRecord>()) == 2)
  }
}

/// A stand-in for iCloud that reports a state and then whatever a test sends it.
final class FakeICloudAccount: ICloudAccount, @unchecked Sendable {
  private let initial: ICloudStatus
  private let stream: AsyncStream<ICloudStatus>
  private let continuation: AsyncStream<ICloudStatus>.Continuation

  init(_ initial: ICloudStatus) {
    self.initial = initial
    (stream, continuation) = AsyncStream.makeStream()
  }

  func status() async -> ICloudStatus { initial }
  func changes() -> AsyncStream<ICloudStatus> { stream }
  func send(_ status: ICloudStatus) { continuation.yield(status) }
}

@MainActor
@Suite("Magic words")
struct MagicWordsTests {
  @Test func everydayWordsUnlessTheSwitchIsOn() throws {
    let suite = "MagicWordsTests-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    #expect(MagicWords.current(in: defaults) == .everyday)
    defaults.set(true, forKey: MagicWords.storageKey)
    #expect(MagicWords.current(in: defaults) == .magic)
  }

  @Test func theSwitchBringsBackTheSpellbookVerbs() {
    #expect(Copy.recipes.conjure.text(MagicWords.wording(false)) == "New recipe")
    #expect(Copy.recipes.conjure.text(MagicWords.wording(true)) == "Conjure a recipe")
    #expect(EnvironmentValues().wording == .everyday)
  }
}
