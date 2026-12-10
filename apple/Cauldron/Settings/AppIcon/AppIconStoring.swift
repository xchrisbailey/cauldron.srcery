import CauldronKit

/// Persists the chosen app icon locally per device.
@MainActor
protocol AppIconStoring: AnyObject {
  var storedIcon: AppIcon { get set }
}
