import Bedrock
import CauldronKit
import Foundation
import SwiftUI
import Testing

@testable import Cauldron

@MainActor
@Suite("App icon controller")
struct AppIconControllerTests {
  @Test func selectingEachIconUpdatesStatePersistsAndCallsApplier() async {
    let store = InMemoryAppIconStore()
    let applier = RecordingAppIconApplier()
    let controller = AppIconController(store: store, applier: applier)

    #expect(controller.selectedIcon == .porcelainBrew)

    for icon in [AppIcon.cobaltEnamel, .castIron, .openSimmer, .porcelainBrew] {
      await controller.select(icon)
      #expect(controller.selectedIcon == icon)
      #expect(store.storedIcon == icon)
      #expect(controller.lastError == nil)
    }

    #expect(applier.appliedIcons == [.cobaltEnamel, .castIron, .openSimmer, .porcelainBrew])
    #expect(applier.currentAlternateIconName == nil)
  }

  @Test func selectingAlreadyActiveIconIsANoOp() async {
    let store = InMemoryAppIconStore(storedIcon: .castIron)
    let applier = RecordingAppIconApplier(
      currentAlternateIconName: AppIcon.castIron.alternateIconName)
    let controller = AppIconController(store: store, applier: applier)

    await controller.select(.castIron)

    #expect(applier.appliedIcons.isEmpty)
    #expect(controller.selectedIcon == .castIron)
  }

  @Test func userDefaultsStoreRoundTripsAndFallsBackToDefault() throws {
    let suite = "AppIconStoreTests-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }

    let store = UserDefaultsAppIconStore(defaults: defaults)
    #expect(store.storedIcon == .porcelainBrew)

    for icon in [AppIcon.cobaltEnamel, .castIron, .openSimmer] {
      store.storedIcon = icon
      #expect(UserDefaultsAppIconStore(defaults: defaults).storedIcon == icon)
    }

    store.storedIcon = .porcelainBrew
    #expect(defaults.string(forKey: AppIcon.storageKey) == nil)
    #expect(UserDefaultsAppIconStore(defaults: defaults).storedIcon == .porcelainBrew)

    defaults.set("unknown-icon", forKey: AppIcon.storageKey)
    #expect(UserDefaultsAppIconStore(defaults: defaults).storedIcon == .porcelainBrew)
  }

  @Test func appIconIsKeptPerDeviceAndNeverSyncedInPreferencesRecord() {
    let preferences = Mirror(reflecting: PreferencesRecord()).children.compactMap(\.label)
    #expect(!preferences.contains { $0.lowercased().contains("icon") })
  }

  @Test func restoreOnLaunchAppliesSavedAlternateAndSkipsDefault() async {
    let alternateStore = InMemoryAppIconStore(storedIcon: .openSimmer)
    let alternateApplier = RecordingAppIconApplier()
    let alternateController = AppIconController(store: alternateStore, applier: alternateApplier)

    await alternateController.restoreOnLaunch()
    #expect(alternateApplier.appliedIcons == [.openSimmer])
    #expect(alternateController.selectedIcon == .openSimmer)

    let defaultStore = InMemoryAppIconStore(storedIcon: .porcelainBrew)
    let defaultApplier = RecordingAppIconApplier()
    let defaultController = AppIconController(store: defaultStore, applier: defaultApplier)

    await defaultController.restoreOnLaunch()
    #expect(defaultApplier.appliedIcons.isEmpty)
    #expect(defaultController.selectedIcon == .porcelainBrew)
  }

  @Test func reconcileWithSystemAlignsSelectionAndStore() {
    let store = InMemoryAppIconStore(storedIcon: .cobaltEnamel)
    let applier = RecordingAppIconApplier(
      currentAlternateIconName: AppIcon.castIron.alternateIconName)
    let controller = AppIconController(store: store, applier: applier)

    controller.reconcileWithSystem()

    #expect(controller.selectedIcon == .castIron)
    #expect(store.storedIcon == .castIron)
  }

  @Test func failingApplierRollsBackSelectionAndSetsError() async {
    let store = InMemoryAppIconStore(storedIcon: .cobaltEnamel)
    let applier = RecordingAppIconApplier(
      currentAlternateIconName: AppIcon.cobaltEnamel.alternateIconName,
      errorToThrow: TestApplierError.rejected
    )
    let controller = AppIconController(store: store, applier: applier)

    await controller.select(.openSimmer)

    #expect(controller.selectedIcon == .cobaltEnamel)
    #expect(store.storedIcon == .cobaltEnamel)
    #expect(controller.lastError == TestApplierError.rejected.localizedDescription)

    controller.clearError()
    #expect(controller.lastError == nil)
  }

  @Test func sectionRendersInLightDarkAndAccessibilityDynamicType() {
    for scheme in [ColorScheme.light, .dark] {
      for dynamicType in [DynamicTypeSize.large, .accessibility3] {
        let view = Form {
          AppIconSection()
        }
        .formStyle(.grouped)
        .brandForm()
        .tint(Brand.Colors.primary)
        .bedrockFontSet(.geist)
        .environment(AppIconController.preview(selectedIcon: .cobaltEnamel))
        .environment(\.colorScheme, scheme)
        .environment(\.dynamicTypeSize, dynamicType)
        .frame(width: 390, height: 420)

        let renderer = ImageRenderer(content: view)
        #expect(renderer.cgImage != nil, "AppIconSection in \(scheme), \(dynamicType)")
      }
    }
  }
}

@MainActor
private final class RecordingAppIconApplier: AppIconApplying {
  var currentAlternateIconName: String?
  var appliedIcons: [AppIcon] = []
  var errorToThrow: (any Error)?

  init(currentAlternateIconName: String? = nil, errorToThrow: (any Error)? = nil) {
    self.currentAlternateIconName = currentAlternateIconName
    self.errorToThrow = errorToThrow
  }

  func apply(_ icon: AppIcon) async throws {
    if let errorToThrow {
      throw errorToThrow
    }
    appliedIcons.append(icon)
    currentAlternateIconName = icon.alternateIconName
  }
}

private enum TestApplierError: LocalizedError {
  case rejected

  var errorDescription: String? {
    "Icon change rejected."
  }
}
