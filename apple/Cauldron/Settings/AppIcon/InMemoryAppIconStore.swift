import CauldronKit

/// In-memory icon store used by previews and `.inMemory` test launches.
@MainActor
final class InMemoryAppIconStore: AppIconStoring {
  var storedIcon: AppIcon

  init(storedIcon: AppIcon = .defaultIcon) {
    self.storedIcon = storedIcon
  }
}
