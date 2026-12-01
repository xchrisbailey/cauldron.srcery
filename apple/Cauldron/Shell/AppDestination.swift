import CauldronKit

/// Where the app can be: the recipe box, and Settings. The shell keeps one of these as its
/// selection on every platform, so switching between tabs and a sidebar keeps your place.
enum AppDestination: Hashable, CaseIterable, Identifiable, Sendable {
  case recipes
  case settings

  var id: Self { self }

  /// The sections, in the order the tab bar and sidebar list them. Settings comes after them.
  static let sections: [AppDestination] = [.recipes]

  var title: CopyString {
    switch self {
    case .recipes: Copy.nav.recipes
    case .settings: Copy.settings.title
    }
  }

  /// An SF Symbol.
  var systemImage: String {
    switch self {
    case .recipes: "book.closed"
    case .settings: "gearshape"
    }
  }
}

extension AppLink {
  /// The section a link opens.
  var destination: AppDestination {
    switch self {
    case .sharedDraft: .recipes
    }
  }
}
