import CauldronKit
import Observation

/// Coordinates app icon selection, per-device persistence, launch restoration, and rollback on failure.
@MainActor @Observable
final class AppIconController {
  private(set) var selectedIcon: AppIcon
  private(set) var lastError: String?

  @ObservationIgnored private let store: any AppIconStoring
  @ObservationIgnored private let applier: any AppIconApplying

  init(store: any AppIconStoring, applier: any AppIconApplying) {
    self.store = store
    self.applier = applier
    self.selectedIcon = store.storedIcon
  }

  static func forLaunch(mode: CauldronStore.Mode) -> AppIconController {
    switch mode {
    case .synced, .local:
      AppIconController(store: UserDefaultsAppIconStore(), applier: LiveAppIconApplier())
    case .inMemory, .unavailable:
      AppIconController(store: InMemoryAppIconStore(), applier: NoOpAppIconApplier())
    }
  }

  static func preview(selectedIcon: AppIcon = .defaultIcon) -> AppIconController {
    AppIconController(
      store: InMemoryAppIconStore(storedIcon: selectedIcon),
      applier: NoOpAppIconApplier(currentAlternateIconName: selectedIcon.alternateIconName)
    )
  }

  /// Applies `icon` through the platform applier and persists it on success.
  func select(_ icon: AppIcon) async {
    guard icon != selectedIcon else { return }
    let previous = selectedIcon
    lastError = nil
    do {
      try await applier.apply(icon)
      selectedIcon = icon
      store.storedIcon = icon
    } catch {
      selectedIcon = previous
      if store.storedIcon != previous {
        store.storedIcon = previous
      }
      lastError = error.localizedDescription
    }
  }

  /// Re-applies a saved alternate icon on macOS launch while leaving `.defaultIcon` untouched.
  func restoreOnLaunch() async {
    let saved = store.storedIcon
    selectedIcon = saved
    guard saved != .defaultIcon, applier.currentAlternateIconName != saved.alternateIconName else {
      return
    }
    lastError = nil
    do {
      try await applier.apply(saved)
    } catch {
      selectedIcon = AppIcon(alternateIconName: applier.currentAlternateIconName)
      lastError = error.localizedDescription
    }
  }

  /// Reconciles `selectedIcon` and persisted storage with the platform's active alternate icon.
  func reconcileWithSystem() {
    let systemIcon = AppIcon(alternateIconName: applier.currentAlternateIconName)
    if selectedIcon != systemIcon {
      selectedIcon = systemIcon
    }
    if store.storedIcon != systemIcon {
      store.storedIcon = systemIcon
    }
  }

  func clearError() {
    lastError = nil
  }
}
