import CauldronKit
import Foundation

#if os(macOS)
  import AppKit
#elseif os(iOS)
  import UIKit
#endif

/// Applies the chosen app icon on macOS (Dock/App Switcher runtime icon) and iOS (alternate icon API).
@MainActor
final class LiveAppIconApplier: AppIconApplying {
  #if os(macOS)
    private(set) var currentAlternateIconName: String?

    func apply(_ icon: AppIcon) async throws {
      if icon == .defaultIcon {
        NSApplication.shared.applicationIconImage = nil
        currentAlternateIconName = nil
        return
      }
      guard let image = NSImage(named: icon.previewAssetName) else {
        throw IconError.missingAsset(icon.previewAssetName)
      }
      NSApplication.shared.applicationIconImage = image
      currentAlternateIconName = icon.alternateIconName
    }

    private enum IconError: LocalizedError {
      case missingAsset(String)

      var errorDescription: String? {
        switch self {
        case .missingAsset(let name):
          Copy.settings.appIcon.missingAsset(name).text
        }
      }
    }
  #elseif os(iOS)
    var currentAlternateIconName: String? {
      UIApplication.shared.alternateIconName
    }

    func apply(_ icon: AppIcon) async throws {
      try await UIApplication.shared.setAlternateIconName(icon.alternateIconName)
    }
  #else
    private(set) var currentAlternateIconName: String?

    func apply(_ icon: AppIcon) async throws {
      currentAlternateIconName = icon.alternateIconName
    }
  #endif
}
