/// Selectable app icons in Settings › App icon.
public enum AppIcon: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
  case porcelainBrew
  case cobaltEnamel
  case castIron
  case openSimmer

  /// Default icon bundled as `Cauldron.icon`.
  public static let defaultIcon: AppIcon = .porcelainBrew

  /// The per-device `UserDefaults` key storing the selected icon's raw value.
  public static let storageKey = "appIcon"

  public var id: String { rawValue }

  /// Localized-ready display name, shared across everyday and magic wordings.
  public var displayName: CopyString {
    Copy.settings.appIcon.name(self)
  }

  /// Alternate icon identifier registered with the system, or `nil` for the default icon.
  public var alternateIconName: String? {
    switch self {
    case .porcelainBrew: nil
    case .cobaltEnamel: "CobaltEnamel"
    case .castIron: "CastIron"
    case .openSimmer: "OpenSimmer"
    }
  }

  /// Asset catalog image name for the squircle preview shown in Settings.
  public var previewAssetName: String {
    switch self {
    case .porcelainBrew: "AppIconPreview-PorcelainBrew"
    case .cobaltEnamel: "AppIconPreview-CobaltEnamel"
    case .castIron: "AppIconPreview-CastIron"
    case .openSimmer: "AppIconPreview-OpenSimmer"
    }
  }

  /// Resolves a platform alternate-icon name back to a catalog case, falling back to `.porcelainBrew`.
  public init(alternateIconName: String?) {
    self = Self.allCases.first { $0.alternateIconName == alternateIconName } ?? .defaultIcon
  }

  /// Resolves a stored `UserDefaults` raw value, falling back to `.porcelainBrew` when missing or unrecognized.
  public static func resolve(storedRawValue: String?) -> AppIcon {
    storedRawValue.flatMap(Self.init(rawValue:)) ?? .defaultIcon
  }
}
