import Bedrock
import CauldronImports
import CauldronKit
import SwiftData
import SwiftUI

/// The recipes section: the library as a list of cards with search and sort, and the recipe
/// beside it. Where there is room (a Mac, an iPad) the two sit side by side; on iPhone a recipe
/// opens over the list. The shell already has a sidebar, so this doesn't nest a split view in it.
struct RecipesRoot: View {
  /// Whether this is the iPhone's search tab: the library under the system's bottom search
  /// field. The Recipes tab beside it then has no field of its own.
  var searchTab = false
  @Environment(\.wording) private var wording
  @Query(filter: #Predicate<RecipeRecord> { $0.deletedAt == nil })
  private var recipes: [RecipeRecord]
  @Environment(\.searchKeywords) private var searchKeywords
  @State private var search = ""
  @State private var searchCache = RecipeSearchCache()
  @State private var sort = RecipeSort.recent
  /// The tag the library is narrowed to, by its name in lowercase.
  @State private var tagFilter: String?
  /// Whether the tag rename sheet is open (on the tag in `tagFilter`).
  @State private var renamingTag = false
  /// Whether ⌘K's search of the recipes is open, and whether New Recipe is open.
  @State private var libraryCommands = LibraryCommands()
  /// Transient detail state kept above `sideBySide` so folding/unfolding preserves open sheets
  /// and checked ingredients.
  @State private var detailStore = RecipeDetailStore()
  /// The recipe open beside the list.
  @State private var selection: UUID?
  /// The recipes open over the list, on iPhone.
  @State private var path: [UUID] = []
  @State private var banishing: RecipeRecord?
  /// Whether +'s choice between a new recipe and an import is open.
  @State private var choosingNew = false
  private struct ImportPresentation: Identifiable {
    let id = UUID()
    let model: ImportModel
  }

  /// Distill, with a token owned by this particular presentation.
  @State private var distilling: ImportPresentation?
  @State private var sharedSession: SharedDraftSession?
  @State private var sharedImportModel: ImportModel?
  @State private var presentedSharedID: UUID?
  @Environment(\.modelContext) private var context
  @Environment(\.pageFetcher) private var fetcher
  @Environment(\.recipeTextReader) private var reader
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(RecipeAIService.self) private var ai: RecipeAIService?
  /// What was shared to Cauldron and waits to be imported; nil under test and in previews.
  @Environment(SharedImportQueue.self) private var sharing: SharedImportQueue?
  /// What the banner at the bottom says, and a count that restarts its timer.
  @State private var notice: RecipeNotice?
  @State private var noticeCount = 0
  #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  #else
    @Environment(\.openWindow) private var openWindow
    @FocusState private var searchFocused: Bool
  #endif

  private var sideBySide: Bool {
    #if os(iOS)
      horizontalSizeClass == .regular
    #else
      true
    #endif
  }

  var body: some View {
    Group {
      if sideBySide {
        split
      } else {
        stack
      }
    }
    .sheet(isPresented: $libraryCommands.conjuring) {
      RecipeEditorSheet(recipe: nil) { open($0) }
    }
    .sheet(isPresented: $libraryCommands.summoning) {
      RecipeSummonSheet(recipes: recipes, searchCache: searchCache) { recipe in
        libraryCommands.summoning = false
        open(recipe)
      }
    }
    .sheet(isPresented: $renamingTag) {
      TagRenameSheet(
        name: tagOptions.first { $0.key == tagFilter }?.name ?? tagFilter ?? "",
        onRename: renameTag)
    }
    .sheet(
      item: $sharedSession,
      onDismiss: {
        if let id = presentedSharedID { sharing?.closedSession(id) }
        presentedSharedID = nil
        sharedImportModel = nil
      }
    ) { session in
      if let model = sharedImportModel {
        ImportSheet(
          model: model, shared: session, waiting: sharing?.waiting ?? 0,
          onSaved: { open($0) },
          onOpenDuplicate: { id in
            sharedSession = nil
            if let existing = recipes.first(where: { $0.id == id }) { open(existing) }
          })
      } else {
        RecipeEditorSheet(
          recipe: nil, importing: sharedReview(session), shared: session,
          onSaved: { open($0) },
          onOpenDuplicate: { id in
            sharedSession = nil
            if let existing = recipes.first(where: { $0.id == id }) { open(existing) }
          })
      }
    }
    .sheet(item: $distilling) { presentation in
      ImportSheet(
        model: presentation.model, waiting: sharing?.waiting ?? 0, onSaved: { open($0) },
        onOpenDuplicate: { id in
          distilling = nil
          if let existing = recipes.first(where: { $0.id == id }) { open(existing) }
        }
      )
      .onAppear { sharing?.importOpened(presentation.id) }
      .onDisappear { sharing?.importClosed(presentation.id) }
    }
    .onDisappear {
      if let presentation = distilling { sharing?.importClosed(presentation.id) }
    }
    // A foldable iPhone that opens or closes keeps the recipe it had open: the list's
    // selection becomes the pushed page, and the pushed page becomes the selection.
    .onChange(of: sideBySide) { _, beside in
      if beside {
        selection = path.last
        path = []
      } else {
        path = selection.map { [$0] } ?? []
      }
    }
    .onChange(of: selection) { _, next in
      if sideBySide { detailStore.keepOnly(next) }
    }
    .onChange(of: path) { _, next in
      if !sideBySide { detailStore.keepOnly(next.last) }
    }
    #if os(macOS)
      .focusedSceneValue(libraryCommands)
      .onChange(of: libraryCommands.findCount) { searchFocused = true }
      .onChange(of: libraryCommands.importCount) { startDistilling() }
    #else
      // ⌘K on an iPad or iPhone with a keyboard, as the Mac's menu has it.
      .background {
        Button(Copy.recipes.summon.text(wording)) { libraryCommands.summon() }
        .keyboardShortcut("k", modifiers: .command)
        .frame(width: 0, height: 0)
        .opacity(0)
        .accessibilityHidden(true)
      }
    #endif
    .safeAreaInset(edge: .bottom, spacing: 0) {
      if let notice {
        RecipeNoticeBanner(notice: notice, onUndo: undo)
          .padding(Space.s4)
          .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
      }
    }
    // Something shared waits for its turn: once nothing else is open, its import opens here.
    // The pause lets a sheet that has just closed finish going.
    .task(id: sharing?.readyToOpen ?? false) {
      guard sharing?.readyToOpen == true else { return }
      try? await Task.sleep(for: .milliseconds(350))
      guard !Task.isCancelled else { return }
      startShared()
    }
    .task(id: noticeCount) {
      guard let shown = notice else { return }
      let seconds = shown.undoLabel == nil ? 3 : 6
      try? await Task.sleep(for: .seconds(seconds))
      if !Task.isCancelled { withAnimation { notice = nil } }
    }
    .confirmationDialog(
      // copylint:ignore -- preserve empty title while this dialog is hidden
      Text(
        verbatim: banishing.map { Copy.recipes.banishConfirm($0.title).verb.text(wording) } ?? ""),
      item: $banishing, titleVisibility: .visible
    ) { recipe in
      Button(role: .destructive) {
        banish(recipe)
      } label: {
        Text(verbatim: Copy.recipes.banishConfirm(recipe.title).verb.text(wording))
      }
      Button(role: .cancel) {
      } label: {
        Text(verbatim: Copy.recipeView.cancel.text)
      }
    } message: { recipe in
      Text(verbatim: Copy.recipes.banishConfirm(recipe.title).confirm.text)
    }
  }

  // MARK: Layouts

  private var split: some View {
    #if os(iOS)
      NavigationStack {
        splitContent
      }
    #else
      splitContent
    #endif
  }

  private var splitContent: some View {
    HStack(spacing: 0) {
      library(opening: .beside)
        .frame(minWidth: 280, idealWidth: 340, maxWidth: 380)
      Divider()
      detail(of: selection)
    }
    .background(Brand.Colors.bg)
    .searchable(
      text: $search, placement: .automatic,
      prompt: Text(verbatim: Copy.library.searchPlaceholder.text)
    )
    #if os(macOS)
      .searchFocused($searchFocused)
    #endif
    .toolbar { libraryTools }
    .navigationTitle(AppDestination.recipes.title.text)
  }

  private var stack: some View {
    NavigationStack(path: $path) {
      library(opening: .over)
        .searchableIf(
          searchTab, text: $search,
          prompt: Text(verbatim: Copy.library.searchPlaceholder.text)
        )
        .toolbar { libraryTools }
        .navigationTitle(AppDestination.recipes.title.text)
        .navigationDestination(for: UUID.self) { id in
          // A pushed recipe sets its own navigation title, once the page's title has scrolled away.
          detail(of: id, pushed: true)
        }
    }
  }

  /// Sort, then the one primary action: +, tinted glass at the top right, which offers a new
  /// recipe or Import from a link.
  @ToolbarContentBuilder
  private var libraryTools: some ToolbarContent {
    ToolbarItem {
      Menu {
        Picker(selection: $sort) {
          ForEach(RecipeSort.allCases) { choice in
            Text(verbatim: choice.label.text).tag(choice)
          }
        } label: {
          Text(verbatim: Copy.library.sort.text)
        }
      } label: {
        Label {
          Text(verbatim: Copy.library.sort.text)
        } icon: {
          Image(systemName: "arrow.up.arrow.down")
        }
      }
    }
    if !searchTab {
      ToolbarSpacer(.fixed)
      ToolbarItem(placement: .primaryAction) {
        newRecipeButton
      }
      .visibilityPriority(.high)
    }
  }

  /// + in tinted glass. On iPhone it asks, in a popover from the button, for a new recipe or an
  /// import; the Mac's toolbar offers the two as a menu, as File does.
  @ViewBuilder
  private var newRecipeButton: some View {
    #if os(macOS)
      Menu {
        newRecipeChoices
      } label: {
        newRecipeLabel
      } primaryAction: {
        libraryCommands.newRecipe()
      }
      .accessibilityIdentifier("newRecipe")
    #else
      Button {
        choosingNew = true
      } label: {
        newRecipeLabel
      }
      .brandProminentGlass()
      .accessibilityIdentifier("newRecipe")
      .confirmationDialog(
        Text(verbatim: Copy.recipes.conjure.text(wording)), isPresented: $choosingNew,
        titleVisibility: .hidden
      ) {
        newRecipeChoices
      }
    #endif
  }

  private var newRecipeLabel: some View {
    Label {
      Text(verbatim: Copy.recipes.conjure.text(wording))
    } icon: {
      Image(systemName: "plus")
    }
  }

  @ViewBuilder
  private var newRecipeChoices: some View {
    Button {
      libraryCommands.newRecipe()
    } label: {
      Text(verbatim: Copy.recipes.conjure.text(wording))
    }
    Button(action: startDistilling) {
      Text(verbatim: Copy.recipes.distillFromLink.text(wording))
    }
  }

  private var tagOptions: [TagOption] {
    RecipeLibrary.tagOptions(recipes, selected: tagFilter)
  }

  // MARK: Library

  /// Where a tapped card opens its recipe.
  private enum Opening { case beside, over }

  @ViewBuilder
  private func library(opening: Opening) -> some View {
    let visible = RecipeLibrary.visibleMatches(
      recipes, matching: search, tag: tagFilter, sort: sort,
      index: searchCache.index(for: recipes))
    if recipes.isEmpty {
      EmptyState(systemImage: AppDestination.recipes.systemImage, message: Copy.recipes.empty)
    } else if visible.isEmpty {
      NoMatchesView(
        stillReading: searchKeywords?.stillReading, search: search, onClear: clearFilters)
    } else {
      list(visible, opening: opening)
    }
  }

  @ViewBuilder
  private func list(_ visible: [RecipeMatch], opening: Opening) -> some View {
    switch opening {
    case .beside:
      // The list's selection is the recipe shown beside it.
      macLibraryMenus(
        List(selection: $selection) { rows(visible, opening: opening) }
          .libraryListStyle())
    case .over:
      // No selection here: a list with a selection binding, even a constant one, takes the
      // tap for selecting, so a link in the row never fires. Each row pushes its recipe.
      List { rows(visible, opening: opening) }
        .libraryListStyle()
    }
  }

  /// The exact matches, then any close ones under their own heading.
  @ViewBuilder
  private func rows(_ visible: [RecipeMatch], opening: Opening) -> some View {
    if !tagOptions.isEmpty || tagFilter != nil {
      TagFilterBar(
        options: tagOptions, selection: $tagFilter, onRename: { renamingTag = true }
      )
      .listRowBackground(Color.clear)
      .listRowSeparator(.hidden)
      .listRowInsets(EdgeInsets(top: Space.s1, leading: 0, bottom: Space.s2, trailing: 0))
    }
    Section {
      ForEach(visible.exact) { match in
        row(match, opening: opening)
      }
    }
    CloseMatchesSection(matches: visible) { match in
      row(match, opening: opening)
    }
    if let reading = searchKeywords?.stillReading,
      RecipeLibrary.readingNotice(stillReading: reading, search: search) != nil
    {
      SearchReadingFooter(count: reading)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(
          EdgeInsets(top: Space.s2, leading: Space.s4, bottom: Space.s2, trailing: Space.s4))
    }
  }

  @ViewBuilder
  private func row(_ match: RecipeMatch, opening: Opening) -> some View {
    let recipe = match.recipe
    switch opening {
    case .beside:
      card(recipe, selected: selection == recipe.id, reason: match.reasonLine)
        .tag(recipe.id)
        .libraryRow(recipe, banish: banishButton)
    case .over:
      // The row's background, separator, insets and actions go on the row itself, outside the
      // button: set inside its label they never reach the list, so the system's own row fill and
      // separators showed between the cards.
      Button {
        path.append(recipe.id)
      } label: {
        card(recipe, selected: false, reason: match.reasonLine)
      }
      .buttonStyle(.plain)
      .libraryRow(recipe, banish: banishButton)
    }
  }

  private func card(_ recipe: RecipeRecord, selected: Bool, reason: String?) -> some View {
    RecipeCardView(recipe: recipe, selected: selected, reason: reason)
      .contentShape(Rectangle())
  }
}

extension View {
  /// The system search field, only where `on`: the search tab on iPhone. Elsewhere on iPhone
  /// the library has no field of its own, since the search tab is beside the tab bar.
  @ViewBuilder
  fileprivate func searchableIf(_ on: Bool, text: Binding<String>, prompt: Text) -> some View {
    if on {
      searchable(text: text, prompt: prompt)
    } else {
      self
    }
  }

  /// A library card as a list row: no fill of its own, no separator, a little air, and the
  /// actions for banishing it.
  fileprivate func libraryRow<Banish: View>(
    _ recipe: RecipeRecord, banish: @escaping (RecipeRecord) -> Banish
  ) -> some View {
    self
      .listRowBackground(Color.clear)
      .listRowSeparator(.hidden)
      .listRowInsets(
        EdgeInsets(top: Space.s1, leading: Space.s3, bottom: Space.s1, trailing: Space.s3)
      )
      .swipeActions(edge: .trailing) { banish(recipe) }
      #if os(iOS)
        .contextMenu { banish(recipe) }
      #endif
  }

  fileprivate func libraryListStyle() -> some View {
    self
      .listStyle(.plain)
      .scrollContentBackground(.hidden)
      .background(Brand.Colors.bg)
  }
}

extension RecipesRoot {
  fileprivate func macLibraryMenus(_ list: some View) -> some View {
    list
      #if os(macOS)
        // Double-click opens a recipe in a window of its own; so does the menu.
        .contextMenu(forSelectionType: UUID.self) { ids in
          if let id = ids.first, let recipe = recipes.first(where: { $0.id == id }) {
            Button {
              openWindow(value: RecipeWindowRequest(recipeID: id))
            } label: {
              Text(verbatim: Copy.macMenu.openInNewWindow.text)
            }
            Divider()
            banishButton(recipe)
          }
        } primaryAction: { ids in
          for id in ids { openWindow(value: RecipeWindowRequest(recipeID: id)) }
        }
        .onDeleteCommand {
          if let id = selection, let recipe = recipes.first(where: { $0.id == id }) {
            banishing = recipe
          }
        }
      #endif
  }

  private func banishButton(_ recipe: RecipeRecord) -> some View {
    Button(role: .destructive) {
      banishing = recipe
    } label: {
      Text(verbatim: Copy.recipes.banishConfirm(recipe.title).verb.text(wording))
    }
    .tint(Brand.Colors.danger)
  }

  // MARK: Detail

  @ViewBuilder
  private func detail(of id: UUID?, pushed: Bool = false) -> some View {
    if let id, let recipe = recipes.first(where: { $0.id == id }) {
      RecipeDetailView(recipe: recipe, pushed: pushed, detailState: detailStore.state(for: recipe))
      {
        banishing = recipe
      }
      .id(recipe.id)
    } else {
      ContentUnavailableView {
        Label {
          Text(verbatim: AppDestination.recipes.title.text)
        } icon: {
          Image(systemName: AppDestination.recipes.systemImage)
            .foregroundStyle(Brand.Colors.accent)
        }
      } description: {
        Text(verbatim: Copy.libraryNative.selectRecipe.text)
          .bedrockType(.body)
          .foregroundStyle(Brand.Colors.textMuted)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(Brand.Colors.bg)
    }
  }

  /// Opens Distill on a clean form.
  private func startDistilling() {
    guard distilling == nil, sharedSession == nil else { return }
    presentImport(makeImportModel())
  }

  /// Opens Distill running the next thing that was shared, if it may open now.
  private func startShared() {
    guard distilling == nil, sharedSession == nil, !libraryCommands.conjuring else { return }
    if let session = sharing?.nextSession() {
      presentedSharedID = session.id
      if !session.isParsed {
        let model = makeImportModel()
        session.retry(using: model)
        sharedImportModel = model
      } else {
        sharedImportModel = nil
      }
      sharedSession = session
      return
    }
    guard let route = sharing?.next() else { return }
    let model = makeImportModel()
    model.start(sharing: route)
    presentImport(model)
  }

  private func presentImport(_ model: ImportModel) {
    let presentation = ImportPresentation(model: model)
    sharing?.importOpened(presentation.id)
    distilling = presentation
  }

  private func sharedReview(_ session: SharedDraftSession) -> ImportReview {
    let draft = session.draft
    let saved = (try? context.fetch(FetchDescriptor<RecipeRecord>())) ?? []
    let duplicate = DuplicateLinks.find(in: saved, links: [draft.sourceURL]).map {
      ImportReview.Duplicate(id: $0.id, title: $0.title)
    }
    return ImportReview(
      draft: draft, duplicate: duplicate, coverLink: session.retained.parsed?.coverLink)
  }

  private func makeImportModel() -> ImportModel {
    let context = context
    return ImportModel(
      fetcher: fetcher, extractor: ai?.extractor, estimator: ai?.estimator, reader: reader,
      findDuplicate: { links in
        let saved = (try? context.fetch(FetchDescriptor<RecipeRecord>())) ?? []
        return DuplicateLinks.find(in: saved, links: links).map {
          ImportReview.Duplicate(id: $0.id, title: $0.title)
        }
      })
  }

  /// Takes off the search and the tag.
  private func clearFilters() {
    search = ""
    tagFilter = nil
  }

  /// Renames the tag the library is narrowed to, and follows it to its new name.
  private func renameTag(to name: String) -> RecipeTagRename.Failure? {
    guard let key = tagFilter else { return .missing }
    switch RecipeTagRename.rename(key, to: name, in: context) {
    case .success(let renamed):
      tagFilter = renamed
      return nil
    case .failure(let failure):
      return failure
    }
  }

  /// Shows a recipe that was just made, or found, whatever the search and tag say.
  private func open(_ recipe: RecipeRecord) {
    search = ""
    tagFilter = nil
    if sideBySide { selection = recipe.id } else { path = [recipe.id] }
  }

  private func banish(_ recipe: RecipeRecord) {
    RecipeLibrary.banish(recipe)
    if selection == recipe.id { selection = nil }
    path.removeAll { $0 == recipe.id }
    banishing = nil
    show(.banished(recipe))
  }

  /// Takes back the banish the banner is offering.
  private func undo() {
    guard case .banished(let recipe) = notice else { return }
    RecipeLibrary.restore(recipe)
    show(.restored)
  }

  private func show(_ next: RecipeNotice) {
    withAnimation { notice = next }
    noticeCount += 1
    AccessibilityNotification.Announcement(next.text(wording)).post()
  }
}

/// Caches transient `RecipeDetailState` per open recipe above the `sideBySide` layout branch
/// so folding/unfolding iPhone Duo preserves open sheets, scale, and ticked ingredients.
@MainActor
private final class RecipeDetailStore {
  private var states: [UUID: RecipeDetailState] = [:]

  func state(for recipe: RecipeRecord) -> RecipeDetailState {
    if let existing = states[recipe.id] { return existing }
    let created = RecipeDetailState(servings: recipe.servings)
    states[recipe.id] = created
    return created
  }

  func keepOnly(_ id: UUID?) {
    guard let id else {
      states.removeAll()
      return
    }
    states = states.filter { $0.key == id }
  }
}

#if DEBUG
  #Preview("Library") {
    let container = RecipePreviewData.container()
    RecipesRoot()
      .environment(\.macroMajor, .installed)
      .modelContainer(container)
  }
#endif
