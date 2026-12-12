import CauldronKit
import SwiftData
import SwiftUI

/// The app's frame: tabs on iPhone and iPad, and a sidebar next to the section on a Mac.
/// The selection lives here, so a window that changes size keeps its place.
///
/// On iPhone and iPad the tabs are one `TabView` whatever the width. It draws a tab bar in a
/// compact width and offers a sidebar in a regular one, without rebuilding the sections. A
/// foldable iPhone changes width when it opens or closes, and swapping the whole frame then
/// would close an open recipe, a sheet or brew mode.
struct AppShell: View {
  @State private var destination = AppDestination.recipes
  #if os(iOS)
    /// The tab bar's selection: a section, or the search tab beside the bar.
    @State private var tab = ShellTab.destination(.recipes)
  #endif
  @Environment(\.modelContext) private var context
  @Environment(SyncStatusModel.self) private var sync
  @Environment(SharedImportQueue.self) private var sharing: SharedImportQueue?
  #if os(iOS)
    /// Brew mode covers the whole app from here, so it stays open when the width changes.
    @State private var brew = BrewLauncher()
  #endif

  var body: some View {
    Group {
      #if os(iOS)
        tabs
      #else
        sidebar
      #endif
    }
    .safeAreaInset(edge: .top, spacing: 0) {
      VStack {
        SyncBanner(status: sync.status)
        if let sharing, sharing.waiting > 0, !sharing.readyToOpen {
          SharedWaitingBadge(count: sharing.waiting)
        }
      }
    }
    .background(Brand.Colors.bg)
    #if os(iOS)
      .environment(brew)
      .fullScreenCover(item: $brew.session) { session in
        BrewScreen(model: session.model, recipe: session.recipe, onClose: { brew.session = nil })
      }
    #endif
    // Something shared to Cauldron opens its import in Recipes.
    .onChange(of: sharing?.readyToOpen ?? false, initial: true) { _, ready in
      if ready { destination = .recipes }
    }
    #if os(iOS)
      .onChange(of: destination) { _, next in tab = .destination(next) }
    #endif
    .onOpenURL { url in
      if let link = AppLink(url: url) { open(link) }
    }
    #if os(macOS)
      // Prefer this main window for routes. The main WindowGroup also accepts external
      // events, so SwiftUI can create a window when all main windows have been closed.
      .handlesExternalEvents(preferring: ["*"], allowing: ["*"])
    #endif
  }

  /// Goes where a `cauldron://` link points.
  private func open(_ link: AppLink) {
    switch link {
    case .sharedDraft(let id): sharing?.request(id, in: context)
    }
  }

  #if os(iOS)
    /// The system tab bar, in Liquid Glass, with the search tab as the glass button beside it.
    /// Search opens a glass field at the bottom over the library's results.
    private var tabs: some View {
      TabView(selection: $tab) {
        ForEach(AppDestination.allCases) { destination in
          Tab(value: ShellTab.destination(destination)) {
            AppDestinationView(destination: destination)
          } label: {
            AppDestinationLabel(destination: destination)
          }
        }
        Tab(value: ShellTab.search, role: .search) {
          RecipesRoot(searchTab: true).foregroundStyle(Brand.Colors.text)
        }
      }
      // Picking the search tab opens its field at once, with the keyboard up. Without this the
      // field sat collapsed in the navigation bar over a list, until the list was pulled down.
      .tabViewSearchActivation(.searchTabSelection)
      .tabViewStyle(.sidebarAdaptable)
      .defaultTabBarPlacement(.sidebar)
      .onChange(of: tab) { _, next in
        if case .destination(let section) = next { destination = section }
      }
    }
  #endif

  #if os(macOS)
    private func sidebarRow(_ row: AppDestination) -> some View {
      AppDestinationLabel(destination: row).tag(row)
    }

    private var sidebar: some View {
      // `List` selection is optional; a deselect keeps the current destination.
      let selection = Binding<AppDestination?>(
        get: { destination },
        set: { if let next = $0 { destination = next } })
      return NavigationSplitView {
        List(selection: selection) {
          Section {
            ForEach(AppDestination.sections) { section in
              sidebarRow(section)
            }
          }
          Section {
            sidebarRow(.settings)
          }
        }
        // The system's glass sidebar: no background of our own over it.
        .listStyle(.sidebar)
        .navigationTitle(Copy.ui.appName.text)
      } detail: {
        AppDestinationView(destination: destination)
      }
    }
  #endif
}

#if os(iOS)
  /// What the iPhone's tab bar can select: one of the sections, or the search tab.
  enum ShellTab: Hashable {
    case destination(AppDestination)
    case search
  }
#endif

/// A destination's icon and name, for a tab or a sidebar row.
struct AppDestinationLabel: View {
  let destination: AppDestination

  var body: some View {
    Label {
      Text(verbatim: destination.title.text)
    } icon: {
      Image(systemName: destination.systemImage)
    }
    .accessibilityIdentifier(destination.systemImage)
  }
}

/// The screen a destination opens, with the brand's text colour set once at its root. Each
/// section's root is its own view, in its own folder. The sidebar and tab bar are left to the
/// system, so a selected row keeps its contrast.
struct AppDestinationView: View {
  let destination: AppDestination

  var body: some View {
    root.foregroundStyle(Brand.Colors.text)
  }

  @ViewBuilder
  private var root: some View {
    switch destination {
    case .recipes: RecipesRoot()
    case .settings: SettingsView()
    }
  }
}
