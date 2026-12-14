import CauldronImports
import CauldronKit
import Network
import SwiftData
import SwiftUI
#if DEBUG && os(macOS)
  import Darwin
#endif

@main
struct CauldronApp: App {
  private let container: ModelContainer
  private let changeStamps: ChangeStamps
  @Environment(\.scenePhase) private var scenePhase
  /// Read here so the Cook mode window's title follows the Magic words switch.
  @AppStorage(MagicWords.storageKey) private var magicWords = false
  @State private var sync = SyncStatusModel(
    account: LiveICloudAccount(mode: CauldronStore.launchMode))
  @State private var ai = RecipeAIService.forLaunch(mode: CauldronStore.launchMode)
  @State private var reminders = RemindersService.forLaunch(mode: CauldronStore.launchMode)
  /// Hands a recipe's macros to Macro Major, on iPhones that have it installed. Nothing to open
  /// on the Mac, and under test.
  @State private var macroMajor = MacroMajorLauncher.forLaunch(mode: CauldronStore.launchMode)
  /// Writes search keywords after a save, on the device's own model and nowhere else. Under test
  /// there is no model.
  @State private var keywords = SearchKeywordRunner(
    writer: CauldronStore.launchMode == .synced || CauldronStore.launchMode == .local
      ? OnDeviceSearchKeywordWriter() : NoSearchKeywordWriter())
  /// What the share extension left for the app; never picked up under test.
  @State private var sharedImports = SharedImportQueue(
    enabled: CauldronStore.launchMode == .synced || CauldronStore.launchMode == .local)
  @State private var appIcons = AppIconController.forLaunch(mode: CauldronStore.launchMode)

  init() {
    #if DEBUG && os(macOS)
      if CauldronStore.requestsSchemaInitialization(
        arguments: CommandLine.arguments, environment: ProcessInfo.processInfo.environment)
      {
        do {
          try CauldronStore.initializeDevelopmentSchema()
          print(
            "CloudKit Development schema initialized. Review and deploy it in CloudKit Console.")
          exit(EXIT_SUCCESS)
        } catch {
          FileHandle.standardError.write(
            Data("CloudKit schema initialization failed: \(error.localizedDescription)\n".utf8))
          exit(EXIT_FAILURE)
        }
      }
    #endif
    Brand.Fonts.register()
    AppearanceChoice.migrateStoredValue()
    do {
      container = try CauldronStore.container(CauldronStore.launchMode)
    } catch {
      // Without its store the app can do nothing useful, and carrying on in memory would
      // quietly lose whatever was entered.
      fatalError("Cauldron couldn't open its data store: \(error)")
    }
    changeStamps = ChangeStamps(on: container.mainContext)
    CauldronStore.tidyAtLaunch(container.mainContext, mode: CauldronStore.launchMode)
    // The share sheet's duplicate check reads this, so it starts from what the store holds.
    SavedLinksIndex.live.rewrite(from: container.mainContext)
    // An export left in the temporary folder is a full copy of the cook's data.
    if CauldronStore.launchMode == .synced || CauldronStore.launchMode == .local {
      ExportFiles.sweep()
    }
    // Takes the notification delegate now, so a timer that ends with the app open shows its
    // banner even when no recipe has been brewed since launch.
    if CauldronStore.launchMode == .synced || CauldronStore.launchMode == .local {
      _ = LiveBrewAlerts.shared
    }
    #if DEBUG
      // Demo data, only when launched with `-seed`, and only into an empty store.
      do {
        try DebugSeed.populateIfRequested(
          arguments: CommandLine.arguments, environment: ProcessInfo.processInfo.environment,
          mode: CauldronStore.launchMode,
          context: ModelContext(container), today: DebugSeed.today())
      } catch {
        fatalError("Cauldron couldn't seed its data store: \(error)")
      }
    #endif
  }

  var body: some Scene {
    WindowGroup(id: "main") {
      AppShell()
        #if os(macOS)
          // The sidebar, the library and a recipe side by side need this much; below it the
          // recipe page is cramped.
          .frame(minWidth: 960, minHeight: 600)
        #endif
        .environment(sync)
        .environment(ai)
        .environment(appIcons)
        .environment(\.searchKeywords, keywords)
        .environment(\.macroMajor, macroMajor)
        .remindersScene(reminders)
        .sharedImports(sharedImports, ai: ai, keywords: keywords)
        .task {
          guard CauldronStore.launchMode == .synced || CauldronStore.launchMode == .local else {
            return
          }
          #if os(macOS)
            await appIcons.restoreOnLaunch()
          #elseif os(iOS)
            appIcons.reconcileWithSystem()
          #endif
        }
        .task {
          guard CauldronStore.launchMode == .synced || CauldronStore.launchMode == .local else {
            return
          }
          await sync.run()
        }
        // The share extension reads the AI choices from the App Group, so they follow Settings
        // there whenever the app comes forward or goes away.
        .onChange(of: scenePhase, initial: true) {
          guard CauldronStore.launchMode == .synced || CauldronStore.launchMode == .local else {
            return
          }
          RecipeAIService.shareChoices(to: RecipeAIService.sharedDefaults)
        }
        // A key moved or changed elsewhere is picked up when the app comes forward, and macro
        // estimates that waited for the AI run then.
        .task(id: scenePhase) {
          guard scenePhase == .active else { return }
          guard CauldronStore.launchMode == .synced || CauldronStore.launchMode == .local else {
            return
          }
          RecipeAIService.moveKeys(mode: CauldronStore.launchMode)
          ai.refreshKey()
          // Started, not awaited: this task is cancelled when the phase changes, and that
          // must not cancel an estimate on its way.
          AIQueueRunner.start(in: container.mainContext, using: ai.estimator)
        }
        // They also run whenever the network comes back.
        .task {
          guard CauldronStore.launchMode == .synced || CauldronStore.launchMode == .local else {
            return
          }
          for await path in NWPathMonitor() where path.status == .satisfied {
            AIQueueRunner.start(in: container.mainContext, using: ai.estimator)
          }
        }
        // Recipes that lack search keywords are read for them, one at a time and at low
        // priority, while the app is forward. The runner owns the work: going to the background
        // asks it to stop, and coming forward starts it or lets it carry on. A model that was
        // unavailable is asked again each time. It never uses the network or a key.
        .onChange(of: scenePhase, initial: true) {
          guard CauldronStore.launchMode == .synced || CauldronStore.launchMode == .local else {
            return
          }
          if scenePhase == .active {
            keywords.startDraining(in: container.mainContext)
            #if os(iOS)
              appIcons.reconcileWithSystem()
            #endif
          } else {
            keywords.stopDraining()
          }
        }
        .cauldronAppearance()
    }
    .modelContainer(container)
    .macWindowSize(width: 1280, height: 820)
    .macReusesWindowForLinks()
    .macMenuBar()
    #if os(macOS)
      // A recipe in a window of its own, one for each recipe.
      WindowGroup(
        Copy.pageTitles.recipe.text, id: WindowID.recipe, for: RecipeWindowRequest.self
      ) { $request in
        if let request {
          RecipeWindow(request: request)
            .environment(sharedImports)
            .environment(sync)
            .environment(ai)
            .environment(\.searchKeywords, keywords)
            .environment(\.macroMajor, macroMajor)
            .remindersScene(reminders)
            .cauldronAppearance()
        }
      }
      .modelContainer(container)
      .defaultSize(width: 920, height: 800)
      // Brew mode, one window for each recipe being cooked.
      WindowGroup(
        Copy.pageTitles.brew.text(MagicWords.wording(magicWords)), id: "brew", for: BrewRequest.self
      ) { $request in
        if let request {
          BrewWindow(request: request)
            .environment(sync)
            .cauldronAppearance()
        }
      }
      .modelContainer(container)
      .defaultSize(width: 760, height: 820)
      Settings {
        SettingsView()
          .environment(sync)
          .environment(ai)
          .environment(appIcons)
          .remindersScene(reminders)
          .frame(minWidth: 480, idealWidth: 540, minHeight: 420, idealHeight: 680)
          .cauldronAppearance()
      }
      .modelContainer(container)
    #endif
  }

}

extension Scene {
  /// The size a Mac window opens at. Other platforms size their own windows.
  fileprivate func macWindowSize(width: CGFloat, height: CGFloat) -> some Scene {
    #if os(macOS)
      defaultSize(width: width, height: height)
    #else
      self
    #endif
  }

  /// A `cauldron://` link from the share sheet goes to the window that is open, not a new one.
  fileprivate func macReusesWindowForLinks() -> some Scene {
    #if os(macOS)
      handlesExternalEvents(matching: ["*"])
    #else
      self
    #endif
  }

  /// The Mac's menu bar.
  fileprivate func macMenuBar() -> some Scene {
    #if os(macOS)
      commands { CauldronCommands() }
    #else
      self
    #endif
  }
}
