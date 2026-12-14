import Bedrock
import CauldronKit
import SwiftData
import SwiftUI

/// Transient UI state for an active `RecipeDetailView`, kept above layout-switching branches
/// so folding/unfolding (e.g. iPhone Duo) preserves scale, ticked ingredients, and open sheets.
@MainActor
@Observable
final class RecipeDetailState {
  struct RemindersPresentation: Identifiable {
    let id = UUID()
    let model: RemindersReviewModel
  }

  var scale: Scale
  /// The ingredients ticked off while cooking. Not kept: it starts empty each time the page
  /// opens, as on the web.
  var checked: Set<Int> = []
  /// The editor, held here so the Recipe menu can open it.
  var editing = false
  /// The Reminders ingredient review sheet, held here so iPhone Duo fold/unfold and menus
  /// preserve it.
  var reminders: RemindersPresentation?
  /// The copy just made, whose editor is open.
  var copy: RecipeRecord?
  var couldntCopy = false

  var hasPresentedSheet: Bool {
    editing || reminders != nil || copy != nil
  }

  init(servings: Int?) {
    self.scale = .initial(servings: servings)
  }
}

/// One recipe: photo, facts, a servings stepper that scales the ingredients, the method, and
/// its macros per serving.
/// Start cooking is the page's one primary action: tinted glass floating over the page on
/// iPhone, and in the toolbar on the Mac. Edit sits in the top bar, with Cooked it today,
/// Duplicate, Print and Delete in its menu.
struct RecipeDetailView: View {
  private enum CookedNote {
    case success(String)
    case failure(String)

    var text: String {
      switch self {
      case .success(let text), .failure(let text): text
      }
    }

    var color: Color {
      switch self {
      case .success: Brand.Colors.successText
      case .failure: Brand.Colors.dangerText
      }
    }
  }

  @Environment(\.wording) private var wording
  let recipe: RecipeRecord
  /// Whether this is the recipe's own window on the Mac, where there is no other window to open.
  let inOwnWindow: Bool
  /// Whether it was pushed onto a phone's navigation stack, whose bar is its own to title. Beside
  /// a list the bar belongs to the whole screen, so the recipe leaves it alone.
  let pushed: Bool
  /// Asked to banish this recipe. The library confirms it and does the deleting.
  let onBanish: () -> Void
  private let externalState: RecipeDetailState?

  @Environment(\.modelContext) private var context
  #if os(iOS)
    @Environment(\.macroMajor) private var macroMajor: MacroMajorLauncher
  #endif
  #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    @State private var commands: RecipeCommands
  #endif
  /// The unit system is the cook's one choice, kept for every page and for brew mode.
  @Query private var preferences: [PreferencesRecord]
  @State private var ownState: RecipeDetailState
  /// What the page says after Cooked it today, for a moment.
  @State private var cookedNote: CookedNote?
  @State private var cookedNoteCount = 0
  /// What the page says after adding ingredients to Reminders, for a moment.
  @State private var remindersNote: String?
  @State private var remindersNoteCount = 0
  /// Where the page's own title ends in the scrolled content, and whether it has scrolled out of
  /// sight. Until it has, the page's title is the only one; the navigation bar's takes over then.
  @State private var titleBottom: CGFloat = .infinity
  @State private var titleScrolledOut = false

  init(
    recipe: RecipeRecord, inOwnWindow: Bool = false, pushed: Bool = false,
    detailState: RecipeDetailState? = nil, onBanish: @escaping () -> Void
  ) {
    self.recipe = recipe
    self.inOwnWindow = inOwnWindow
    self.pushed = pushed
    self.externalState = detailState
    self.onBanish = onBanish
    _ownState = State(initialValue: RecipeDetailState(servings: recipe.servings))
    #if os(macOS)
      _commands = State(
        initialValue: Self.makeCommands(for: recipe, inOwnWindow: inOwnWindow))
    #endif
  }

  private nonisolated static let contentSpace = "recipeContent"

  private var detailState: RecipeDetailState { externalState ?? ownState }

  private var units: UnitSystemChoice { UnitPreference.current(preferences) }

  /// What this page prints, at the scale and in the units on screen.
  private var printout: RecipePrintout {
    RecipePrintout(recipe, scale: detailState.scale, units: units)
  }

  static func canAddToReminders(_ recipe: RecipeRecord) -> Bool {
    !recipe.isBanished && RemindersReviewSelection.hasSendableIngredients(recipe.ingredients)
  }

  static func openReminders(
    for recipe: RecipeRecord,
    state: RecipeDetailState,
    units: UnitSystemChoice = .asWritten
  ) {
    guard canAddToReminders(recipe), !state.hasPresentedSheet else { return }
    state.reminders = RecipeDetailState.RemindersPresentation(
      model: RemindersReviewModel(
        recipe: recipe,
        scale: state.scale,
        unitChoice: units
      )
    )
  }

  #if os(macOS)
    static func makeCommands(for recipe: RecipeRecord, inOwnWindow: Bool) -> RecipeCommands {
      RecipeCommands(
        isBanished: recipe.isBanished,
        canOpenInWindow: !inOwnWindow,
        canSendToReminders: RemindersReviewSelection.hasSendableIngredients(recipe.ingredients))
    }

    static func syncCommands(_ commands: RecipeCommands, for recipe: RecipeRecord) {
      commands.isBanished = recipe.isBanished
      commands.canSendToReminders = RemindersReviewSelection.hasSendableIngredients(
        recipe.ingredients)
    }

    static func focusedCommands(
      _ commands: RecipeCommands,
      state: RecipeDetailState
    ) -> RecipeCommands? {
      state.hasPresentedSheet ? nil : commands
    }
  #endif

  private var remindersDisabled: Bool {
    !Self.canAddToReminders(recipe)
  }

  var body: some View {
    @Bindable var detailState = detailState
    ScrollView {
      VStack(alignment: .leading, spacing: Space.s5) {
        if recipe.photo?.imageData != nil { hero }
        header
        facts
        meta
        columns
        RecipeMacrosSection(recipe: recipe)
      }
      .padding(Space.s5)
      .coordinateSpace(.named(Self.contentSpace))
      .frame(maxWidth: 1040, alignment: .leading)
      .frame(maxWidth: .infinity)
    }
    .background(Brand.Colors.bg)
    #if os(iOS)
      // Start cooking floats over the page in tinted glass; the page scrolls under it.
      .safeAreaBar(edge: .bottom) {
        RecipeBrewAction(recipe: recipe, scale: detailState.scale, fullWidth: true)
        .brandProminentGlass()
        .controlSize(.large)
        .padding(.horizontal, Space.s5)
        .padding(.bottom, Space.s2)
        .frame(maxWidth: 640)
      }
    #endif
    .toolbar { recipeTools }
    .sheet(isPresented: $detailState.editing) { RecipeEditorSheet(recipe: recipe) }
    .sheet(item: $detailState.reminders) { presentation in
      RemindersReviewSheet(
        model: presentation.model,
        onSent: showRemindersSent
      )
      .id(presentation.id)
    }
    .task(id: cookedNoteCount) {
      guard cookedNote != nil else { return }
      try? await Task.sleep(for: .seconds(4))
      if !Task.isCancelled { cookedNote = nil }
    }
    .task(id: remindersNoteCount) {
      guard remindersNote != nil else { return }
      try? await Task.sleep(for: .seconds(4))
      if !Task.isCancelled { remindersNote = nil }
    }
    .onScrollGeometryChange(for: Bool.self) { [titleBottom] geometry in
      geometry.contentOffset.y + geometry.contentInsets.top >= titleBottom
    } action: { _, scrolledOut in
      titleScrolledOut = scrolledOut
    }
    #if os(iOS)
      .navigationBarTitleDisplayMode(.inline)
      .modifier(PushedTitle(pushed: pushed, title: titleScrolledOut ? recipe.title : ""))
    #endif
    .sheet(item: $detailState.copy) { RecipeCopySheet(copy: $0) }
    #if os(macOS)
      .focusedSceneValue(Self.focusedCommands(commands, state: detailState))
      .onChange(of: recipe.isBanished) { _, _ in Self.syncCommands(commands, for: recipe) }
      .onChange(of: recipe.ingredientsData) { _, _ in Self.syncCommands(commands, for: recipe) }
      .onChange(of: commands.editCount) {
        guard !detailState.hasPresentedSheet else { return }
        detailState.editing = true
      }
      .onChange(of: commands.brewCount) {
        guard !detailState.hasPresentedSheet else { return }
        openWindow(value: BrewRequest(recipeID: recipe.id, scale: detailState.scale))
      }
      .onChange(of: commands.openInWindowCount) {
        guard !detailState.hasPresentedSheet else { return }
        openWindow(value: RecipeWindowRequest(recipeID: recipe.id))
      }
      .onChange(of: commands.duplicateCount) {
        guard !detailState.hasPresentedSheet else { return }
        makeCopy()
      }
      .onChange(of: commands.printCount) {
        guard !detailState.hasPresentedSheet else { return }
        RecipePrinting.print(printout)
      }
      .onChange(of: commands.remindersCount) { openReminders() }
    #endif
  }

  // MARK: Top

  private var hero: some View {
    RecipePhotoView(photo: recipe.photo, maxPixel: 1600)
      .frame(maxWidth: .infinity)
      .frame(height: 260)
      .clipShape(RoundedRectangle(cornerRadius: Radius.lg))
      .accessibilityElement()
      .accessibilityLabel(Text(verbatim: Copy.photos.alt(recipe.title).text))
      .accessibilityAddTraits(.isImage)
  }

  private var header: some View {
    VStack(alignment: .leading, spacing: Space.s2) {
      Text(verbatim: recipe.title)
        .bedrockType(.title1)
        .accessibilityAddTraits(.isHeader)
        // The navigation bar has no title to announce until this one scrolls away.
        .accessibilitySortPriority(1)
        .onGeometryChange(for: CGFloat.self) { proxy in
          proxy.frame(in: .named(Self.contentSpace)).maxY
        } action: {
          titleBottom = $0
        }
      if let summary = recipe.summary, !summary.isEmpty {
        Text(verbatim: summary)
          .bedrockType(.body)
          .foregroundStyle(Brand.Colors.textMuted)
      }
    }
  }

  /// Three rows at every width, so a recipe's facts sit in the same places as the next one's:
  /// its times, the servings stepper, and its tags. A row with nothing to show is left out.
  private var facts: some View {
    let times = RecipeTimes(recipe)
    let tags = TagChip.chips(recipe)
    return VStack(alignment: .leading, spacing: Space.s2) {
      if times.total != nil || times.prep != nil || times.cook != nil {
        FlowLayout {
          if let total = times.total { chip(total) }
          if let prep = times.prep { chip("\(prep) \(Copy.recipeView.prep.text)") }
          if let cook = times.cook { chip("\(cook) \(Copy.recipeView.cook.text)") }
        }
      }
      stepper
      if !tags.isEmpty {
        FlowLayout {
          ForEach(tags, id: \.self) { TagChipView(tag: $0) }
        }
      }
    }
  }

  private func chip(_ text: String) -> some View {
    Text(verbatim: text)
      .bedrockType(.code)
      .padding(.horizontal, Space.s2)
      .padding(.vertical, Space.s1)
      .background(Brand.Colors.bgSubtle, in: Capsule())
  }

  private var stepper: some View {
    HStack(spacing: 0) {
      stepButton(.down, symbol: "minus", label: Copy.recipeView.fewer)
      Text(verbatim: RecipeScale.label(detailState.scale))
        .bedrockType(.code)
        .padding(.horizontal, Space.s2)
        .monospacedDigit()
        .accessibilityLabel(Text(verbatim: Copy.recipeView.servingsFor.text))
        .accessibilityValue(Text(verbatim: RecipeScale.label(detailState.scale)))
      stepButton(.up, symbol: "plus", label: Copy.recipeView.more)
    }
    .overlay {
      RoundedRectangle(cornerRadius: Radius.sm).stroke(Brand.Colors.borderStrong, lineWidth: 1)
    }
    .accessibilityElement(children: .contain)
  }

  private func stepButton(_ step: ScaleStep, symbol: String, label: CopyString) -> some View {
    Button {
      detailState.scale = detailState.scale.stepped(step)
    } label: {
      Image(systemName: symbol)
        .bedrockType(.callout)
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .disabled(!detailState.scale.canStep(step))
    .opacity(detailState.scale.canStep(step) ? 1 : 0.4)
    .accessibilityLabel(Text(verbatim: label.text))
  }

  @ViewBuilder
  private var meta: some View {
    let source = recipe.sourceURL.flatMap { $0.isEmpty ? nil : $0 }
    let author = recipe.sourceAuthor.flatMap { $0.isEmpty ? nil : $0 }
    if let cookedNote {
      Text(verbatim: cookedNote.text)
        .bedrockType(.callout)
        .foregroundStyle(cookedNote.color)
    }
    if detailState.couldntCopy {
      Text(verbatim: Copy.errors.internal.text)
        .bedrockType(.callout)
        .foregroundStyle(Brand.Colors.dangerText)
    }
    if source != nil || author != nil || recipe.lastCookedOn != nil {
      FlowLayout {
        if let source {
          if let link = RecipeSource.link(source) {
            Link(destination: link) {
              Text(verbatim: Copy.recipeView.from(RecipeSource.host(source)).text)
                .underline()
            }
            .tint(Brand.Colors.primaryText)
          } else {
            Text(verbatim: source)
          }
        }
        if let author {
          Text(verbatim: Copy.recipeView.by(author).text)
        }
        if let cooked = recipe.lastCookedOn {
          Text(verbatim: Copy.recipeView.lastCooked(RecipeDates.short(cooked)).text)
            .bedrockType(.code)
        }
      }
      .bedrockType(.callout)
      .foregroundStyle(Brand.Colors.textMuted)
    }
  }

  // MARK: Actions

  @ToolbarContentBuilder
  private var recipeTools: some ToolbarContent {
    ToolbarItem {
      Button {
        detailState.editing = true
      } label: {
        Label {
          Text(verbatim: Copy.recipeView.edit.text)
        } icon: {
          Image(systemName: "pencil")
        }
      }
      .disabled(recipe.isBanished)
    }
    .visibilityPriority(.high)
    #if os(iOS)
      ToolbarOverflowMenu {
        overflowActions
      }
    #else
      ToolbarItem {
        Menu {
          overflowActions
        } label: {
          Label {
            Text(verbatim: Copy.recipeView.moreActions.text)
          } icon: {
            Image(systemName: "ellipsis")
          }
        }
      }
      ToolbarItem(placement: .primaryAction) {
        RecipeBrewAction(recipe: recipe, scale: detailState.scale)
          .brandProminentGlass()
      }
      .visibilityPriority(.high)
    #endif
  }

  @ViewBuilder
  private var overflowActions: some View {
    Button(action: markCooked) {
      Label {
        Text(verbatim: Copy.recipeView.markBrewed.text(wording))
      } icon: {
        Image(systemName: "checkmark.circle")
      }
    }
    .disabled(recipe.isBanished)
    Button(action: makeCopy) {
      Label {
        Text(verbatim: Copy.recipeView.duplicate.text)
      } icon: {
        Image(systemName: "plus.square.on.square")
      }
    }
    .disabled(recipe.isBanished)
    Button(action: openReminders) {
      Label {
        Text(verbatim: Copy.reminders.recipe.addAction.text)
      } icon: {
        Image(systemName: "checklist")
      }
    }
    .disabled(remindersDisabled)
    #if os(iOS)
      if macroMajor.isAvailable() {
        Button {
          macroMajor.log(recipe)
        } label: {
          Label {
            Text(verbatim: Copy.recipeView.logInMacroMajor.text)
          } icon: {
            Image(systemName: "arrow.up.forward.app")
          }
        }
        .disabled(macroMajor.isLoggingDisabled(recipe))
      }
    #endif
    printItem
    #if os(macOS)
      if !inOwnWindow {
        Button {
          openWindow(value: RecipeWindowRequest(recipeID: recipe.id))
        } label: {
          Label {
            Text(verbatim: Copy.macMenu.openInNewWindow.text)
          } icon: {
            Image(systemName: "macwindow")
          }
        }
      }
    #endif
    Divider()
    Button(role: .destructive, action: onBanish) {
      Label {
        Text(verbatim: Copy.recipes.banishConfirm(recipe.title).verb.text(wording))
      } icon: {
        Image(systemName: "trash")
      }
    }
  }

  /// The Mac prints straight to its print panel. The phone shares the recipe as a PDF, whose
  /// share sheet has Print, Save to Files and the rest.
  @ViewBuilder
  private var printItem: some View {
    #if os(macOS)
      Button {
        RecipePrinting.print(printout)
      } label: {
        Label {
          Text(verbatim: Copy.recipeView.print.text)
        } icon: {
          Image(systemName: "printer")
        }
      }
    #else
      ShareLink(item: printout, preview: SharePreview(printout.title)) {
        Label {
          Text(verbatim: Copy.recipeView.print.text)
        } icon: {
          Image(systemName: "printer")
        }
      }
    #endif
  }

  /// Marks the recipe cooked today, with the same write Cook mode makes at its last step.
  private func markCooked() {
    let note: CookedNote
    do {
      guard let today = RecipeCooking.today() else { throw RecipeCooking.NoDay() }
      try RecipeCooking.markCooked(recipe, on: today, context: context)
      note = .success(Copy.recipeView.brewedToday.text(wording))
    } catch {
      note = .failure(Copy.errors.internal.text)
    }
    cookedNote = note
    cookedNoteCount += 1
    AccessibilityNotification.Announcement(note.text).post()
  }

  private func openReminders() {
    Self.openReminders(for: recipe, state: detailState, units: units)
  }

  private func showRemindersSent(count: Int, listTitle: String) {
    let message = Copy.reminders.recipe.added(count, to: listTitle).text
    remindersNote = message
    remindersNoteCount += 1
    AccessibilityNotification.Announcement(message).post()
  }

  // MARK: Ingredients and method

  private var columns: some View {
    ViewThatFits(in: .horizontal) {
      HStack(alignment: .top, spacing: Space.s8) {
        ingredients.frame(minWidth: 280, maxWidth: 400, alignment: .leading)
        method.frame(minWidth: 320, maxWidth: .infinity, alignment: .leading)
      }
      VStack(alignment: .leading, spacing: Space.s8) {
        ingredients
        method
      }
    }
  }

  private var ingredients: some View {
    let rows = IngredientRow.rows(
      recipe.ingredients, factor: detailState.scale.factor(recipeServings: recipe.servings),
      system: units)
    let lineCount = rows.filter { if case .line = $0 { true } else { false } }.count
    return VStack(alignment: .leading, spacing: Space.s2) {
      ingredientsHeader(lineCount: lineCount)
      if let remindersNote {
        Label {
          Text(verbatim: remindersNote)
            .bedrockType(.callout)
        } icon: {
          Image(systemName: "checkmark.circle.fill")
        }
        .foregroundStyle(Brand.Colors.successText)
        .accessibilityElement(children: .combine)
      }
      Picker(
        selection: Binding(
          get: { units },
          set: { UnitPreference.set($0, preferences: preferences, in: context) })
      ) {
        Text(verbatim: Copy.recipeView.asWritten.text).tag(UnitSystemChoice.asWritten)
        Text(verbatim: Copy.recipeView.metric.text).tag(UnitSystemChoice.metric)
        Text(verbatim: Copy.recipeView.us.text).tag(UnitSystemChoice.us)
      } label: {
        Text(verbatim: Copy.recipeView.units.text)
      }
      .pickerStyle(.segmented)
      .labelsHidden()
      ForEach(rows.enumerated(), id: \.offset) { offset, row in
        switch row {
        case .heading(let name):
          Text(verbatim: name)
            .bedrockType(.callout)
            .foregroundStyle(Brand.Colors.textMuted)
            .padding(.top, Space.s2)
            .accessibilityAddTraits(.isHeader)
        case .line(let line):
          Toggle(isOn: tick(offset)) {
            IngredientLineView(line: line, done: detailState.checked.contains(offset))
          }
          .toggleStyle(IngredientTickStyle())
        }
      }
    }
  }

  /// Whether the ingredient at a row is ticked off. Rows are counted with their headings, which
  /// stay put when the scale or the units change.
  private func tick(_ offset: Int) -> Binding<Bool> {
    Binding(
      get: { detailState.checked.contains(offset) },
      set: {
        if $0 { detailState.checked.insert(offset) } else { detailState.checked.remove(offset) }
      })
  }

  private var method: some View {
    VStack(alignment: .leading, spacing: Space.s3) {
      sectionTitle(Copy.recipeView.method)
      ForEach(StepRow.rows(recipe.steps).enumerated(), id: \.offset) { _, row in
        switch row {
        case .heading(let name):
          Text(verbatim: name)
            .bedrockType(.callout)
            .foregroundStyle(Brand.Colors.textMuted)
            .accessibilityAddTraits(.isHeader)
        case .step(let number, let text, let timer):
          StepView(number: number, text: text, timer: timer)
        }
      }
      if let notes = recipe.notes, !notes.isEmpty {
        // The cook's tip: a card on `bgSurface` with a hairline, and the sparkle in `accent`.
        HStack(alignment: .top, spacing: Space.s3) {
          Image(systemName: "sparkle")
            .foregroundStyle(Brand.Colors.accent)
            .accessibilityHidden(true)
          Text(verbatim: notes).bedrockType(.body)
        }
        .padding(.horizontal, Space.s3)
        .padding(.vertical, Space.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.Colors.bgSurface, in: RoundedRectangle(cornerRadius: Radius.md))
        .overlay {
          RoundedRectangle(cornerRadius: Radius.md)
            .strokeBorder(Brand.Colors.border, lineWidth: 1)
        }
      }
    }
  }

  private func ingredientsHeader(lineCount: Int) -> some View {
    ViewThatFits(in: .horizontal) {
      HStack(alignment: .center, spacing: Space.s2) {
        sectionTitle(Copy.recipeView.ingredients)
          .fixedSize(horizontal: true, vertical: false)
        Spacer(minLength: Space.s2)
        if lineCount > 0 {
          checkedCount(lineCount: lineCount)
            .fixedSize(horizontal: true, vertical: false)
        }
        addToRemindersPill(singleLine: true)
          .fixedSize(horizontal: true, vertical: false)
      }
      VStack(alignment: .leading, spacing: Space.s2) {
        HStack(alignment: .firstTextBaseline) {
          sectionTitle(Copy.recipeView.ingredients)
          Spacer(minLength: Space.s2)
          if lineCount > 0 {
            checkedCount(lineCount: lineCount)
          }
        }
        addToRemindersPill(singleLine: false)
      }
    }
  }

  private func checkedCount(lineCount: Int) -> some View {
    Text(verbatim: Copy.recipeView.checked(detailState.checked.count, lineCount).text)
      .bedrockType(.code)
      .foregroundStyle(Brand.Colors.textMuted)
  }

  private func addToRemindersPill(singleLine: Bool) -> some View {
    Button(action: openReminders) {
      Label {
        Text(verbatim: Copy.reminders.recipe.addAction.text)
          .lineLimit(singleLine ? 1 : nil)
          .multilineTextAlignment(.leading)
      } icon: {
        Image(systemName: "checklist")
      }
      .bedrockType(.callout)
      .foregroundStyle(Brand.Colors.text)
      .padding(.horizontal, Space.s3)
      .padding(.vertical, Space.s1)
      .frame(minHeight: 32)
      .background(Brand.Colors.bgSubtle, in: Capsule())
      .opacity(remindersDisabled ? 0.4 : 1)
      .frame(minWidth: 44, minHeight: 44)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .disabled(remindersDisabled)
  }

  private func sectionTitle(_ title: CopyString) -> some View {
    Text(verbatim: title.text)
      .bedrockType(.title2)
      .accessibilityAddTraits(.isHeader)
  }

  /// Makes a copy and opens its editor.
  private func makeCopy() {
    guard !recipe.isBanished else { return }
    detailState.couldntCopy = false
    do {
      detailState.copy = try RecipeDuplication.duplicate(recipe, context: context)
    } catch {
      detailState.couldntCopy = true
    }
  }
}

#if os(iOS)
  /// Titles the navigation bar of a recipe pushed onto a stack. Any other recipe leaves the bar be:
  /// setting even an empty title there would blank the list's own.
  private struct PushedTitle: ViewModifier {
    let pushed: Bool
    let title: String

    func body(content: Content) -> some View {
      if pushed {
        // A pushed recipe has the screen to itself: Start cooking floats where the tab bar was.
        content.navigationTitle(title).toolbarVisibility(.hidden, for: .tabBar)
      } else {
        content
      }
    }
  }
#endif

/// A flowing ingredient line, with the amount and unit kept together in Geist Mono.
struct IngredientLineView: View {
  let line: IngredientRow.Line
  /// Ticked off: struck through and quieter.
  var done = false
  @ScaledMetric(relativeTo: TypeStyle.code.textStyle) private var quantitySize: CGFloat = TypeStyle
    .code.size

  var body: some View {
    Text(attributed)
      .bedrockType(.body)
      .multilineTextAlignment(.leading)
      .frame(maxWidth: .infinity, alignment: .leading)
      .fixedSize(horizontal: false, vertical: true)
      .strikethrough(done)
      .foregroundStyle(done ? AnyShapeStyle(Brand.Colors.textMuted) : AnyShapeStyle(.foreground))
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(verbatim: spoken))
  }

  private var attributed: AttributedString {
    var result = AttributedString()
    if let amount = line.amount {
      var value = AttributedString(amount)
      value.font = .brand(.code, size: quantitySize)
      result += value
    }
    if let unit = line.unit {
      if !result.characters.isEmpty { result += AttributedString("\u{00a0}") }
      var unit = AttributedString(unit)
      unit.font = .brand(.code, size: quantitySize)
      unit.foregroundColor = Brand.Colors.textMuted
      result += unit
    }
    // An en space separates the measurement from the ingredient without a fixed column.
    if !result.characters.isEmpty { result += AttributedString("\u{2002}") }
    result += AttributedString(line.text)
    if line.optional {
      var optional = AttributedString(" (\(Copy.recipeView.optional.text))")
      optional.foregroundColor = Brand.Colors.textMuted
      result += optional
    }
    return result
  }

  private var spoken: String {
    let parts = [line.amount, line.unit, line.text]
    return parts.compactMap { $0 }.joined(separator: " ")
      + (line.optional ? " (\(Copy.recipeView.optional.text))" : "")
  }
}

/// A numbered step, with its timer when it has one.
struct StepView: View {
  let number: Int
  let text: String
  let timer: String?
  @ScaledMetric(relativeTo: .footnote) private var badgeSize: CGFloat = 24

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: Space.s3) {
      Text(verbatim: Copy.display.number(number).text)
        .bedrockType(.code)
        .foregroundStyle(Brand.Colors.onPrimary)
        .padding(.horizontal, Space.s1)
        .frame(minWidth: badgeSize, minHeight: badgeSize)
        .background(Brand.Colors.primary, in: Capsule())
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: Space.s1) {
        Text(verbatim: text).bedrockType(.body)
        if let timer {
          // The timer pill: `primaryText` on `primarySubtle`.
          Label {
            Text(verbatim: timer).bedrockType(.code)
          } icon: {
            Image(systemName: "timer")
          }
          .foregroundStyle(Brand.Colors.primaryText)
          .padding(.horizontal, Space.s2)
          .padding(.vertical, Space.s1)
          .background(Brand.Colors.primarySubtle, in: Capsule())
        }
      }
      Spacer(minLength: 0)
    }
    .accessibilityElement(children: .combine)
    .accessibilityLabel(
      Text(
        verbatim: Copy.display.accessibleStepAndTimer(
          Copy.editor.step(number).text, text: text, timer: timer
        ).text))
  }
}

/// A tick box before an ingredient, for crossing it off while cooking. The whole line is the
/// button, and VoiceOver reads it as a switch with the ingredient as its name.
struct IngredientTickStyle: ToggleStyle {
  func makeBody(configuration: Configuration) -> some View {
    Button {
      configuration.isOn.toggle()
    } label: {
      HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
        Image(systemName: configuration.isOn ? "checkmark.circle.fill" : "circle")
          .foregroundStyle(configuration.isOn ? Brand.Colors.primary : Brand.Colors.textMuted)
          .frame(width: 22)
          .accessibilityHidden(true)
        configuration.label
      }
      .frame(minHeight: 44)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
  }
}
