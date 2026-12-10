import CauldronKit

/// In-memory no-op applier used by previews and `.inMemory` launches.
@MainActor
final class NoOpAppIconApplier: AppIconApplying {
  private(set) var currentAlternateIconName: String?

  init(currentAlternateIconName: String? = nil) {
    self.currentAlternateIconName = currentAlternateIconName
  }

  func apply(_ icon: AppIcon) async throws {
    currentAlternateIconName = icon.alternateIconName
  }
}
