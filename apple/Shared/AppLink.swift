import Foundation

/// A `cauldron://` link into the app. The share extension builds them and the app reads them.
/// Shared by the app and its extensions.
enum AppLink: Equatable, Sendable {
  case sharedDraft(UUID)

  static let scheme = "cauldron"

  var url: URL {
    switch self {
    case .sharedDraft(let id):
      URL(string: "\(Self.scheme)://shared-draft/\(id.uuidString)") ?? URL(filePath: "/")
    }
  }

  /// The link `url` stands for, or nil for any other address.
  init?(url: URL) {
    guard url.scheme?.lowercased() == Self.scheme,
      url.host()?.lowercased() == "shared-draft",
      url.query == nil, url.fragment == nil, url.user == nil, url.password == nil,
      url.pathComponents.count == 2, let id = UUID(uuidString: url.lastPathComponent)
    else { return nil }
    self = .sharedDraft(id)
  }
}
