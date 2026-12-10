import CauldronKit

/// Platform-specific applier for changing the app icon at runtime.
@MainActor
protocol AppIconApplying: AnyObject {
  /// The currently active alternate icon name reported by the platform, or `nil` for the default icon.
  var currentAlternateIconName: String? { get }
  /// Applies `icon` on the active platform.
  func apply(_ icon: AppIcon) async throws
}
