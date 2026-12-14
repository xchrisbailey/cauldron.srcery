import CauldronKit
import Foundation
#if os(iOS)
  import UIKit
#endif

/// Hands a saved recipe's per-serving macros to Macro Major through its `macromajor://log` link,
/// which confirms the servings, Meal and Day with the cook before logging anything.
///
/// Macro Major is a separate app that most cooks don't have, so Cauldron asks whether it is
/// installed each time a recipe page draws and shows nothing when it isn't. Every check and the
/// opening go through this value, so a test or a preview can stand in for it and no view touches
/// `UIApplication` itself.
struct MacroMajorLauncher: Sendable {
  /// Whether Macro Major is installed on this device.
  let isAvailable: @MainActor @Sendable () -> Bool
  /// Opens a link, which leaves Cauldron for Macro Major.
  let open: @MainActor @Sendable (URL) -> Void

  /// Nothing to open: the Mac, where Macro Major doesn't run, and previews and test launches,
  /// which never touch the system's app list.
  static let unavailable = MacroMajorLauncher(isAvailable: { false }, open: { _ in })

  /// What a launch uses. Only a real iPhone session may ask the system about Macro Major.
  static func forLaunch(mode: CauldronStore.Mode) -> MacroMajorLauncher {
    switch mode {
    case .synced, .local: live
    case .inMemory, .unavailable: unavailable
    }
  }

  #if os(iOS)
    private static let live = MacroMajorLauncher(
      isAvailable: {
        guard let probe = URL(string: MacroMajorLink.address) else { return false }
        return UIApplication.shared.canOpenURL(probe)
      },
      open: { url in UIApplication.shared.open(url) })
  #else
    private static let live = unavailable
  #endif

  /// The link for this recipe's per-serving macros, or nil when it has none to send. A banished
  /// recipe offers nothing, even though its numbers remain in the store.
  func link(for recipe: RecipeRecord) -> URL? {
    guard !recipe.isBanished else { return nil }
    return MacroMajorLink.url(
      title: recipe.title, macros: recipe.macros, estimated: recipe.macrosSource == .estimated)
  }

  /// Whether a recipe page offers Log in Macro Major at all: Macro Major is installed, and the
  /// recipe has macros to send.
  @MainActor func offersLogging(_ recipe: RecipeRecord) -> Bool {
    isAvailable() && link(for: recipe) != nil
  }

  /// Whether the menu's Log in Macro Major is disabled: a banished recipe, or one with no macros.
  @MainActor func isLoggingDisabled(_ recipe: RecipeRecord) -> Bool {
    link(for: recipe) == nil
  }

  /// Sends the recipe's per-serving macros to Macro Major, from the one link every other check
  /// reads.
  @MainActor func log(_ recipe: RecipeRecord) {
    guard isAvailable(), let url = link(for: recipe) else { return }
    open(url)
  }
}

#if DEBUG
  extension MacroMajorLauncher {
    /// A preview's Macro Major: installed on an iPhone, and opening it does nothing. The Mac has
    /// no Macro Major, so there it stays the nothing the app itself gets.
    #if os(iOS)
      static let installed = MacroMajorLauncher(isAvailable: { true }, open: { _ in })
    #else
      static let installed = unavailable
    #endif
  }
#endif
