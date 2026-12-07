import Bedrock
import CauldronKit
import Foundation
import SwiftData
import SwiftUI
import Synchronization
import Testing

@testable import Cauldron

#if DEBUG
  @MainActor
  @Suite("Reminders review")
  struct RemindersReviewTests {
    private func list(
      id: String,
      title: String,
      sourceID: String = "icloud",
      sourceTitle: String = "iCloud",
      isDefaultSource: Bool = true,
      isWritable: Bool = true
    ) -> RemindersListSummary {
      RemindersListSummary(
        id: id,
        title: title,
        sourceID: sourceID,
        sourceTitle: sourceTitle,
        isDefaultSource: isDefaultSource,
        isWritable: isWritable
      )
    }

    private func makeIngredient(
      section: String? = nil,
      quantity: Quantity? = nil,
      unit: UnitCode? = nil,
      item: String,
      note: String? = nil,
      optional: Bool = false,
      alt: AltMeasure? = nil,
      original: String? = nil
    ) -> Ingredient {
      Ingredient(
        section: section,
        quantity: quantity,
        unit: unit,
        item: item,
        note: note,
        optional: optional,
        alt: alt,
        original: original ?? item,
        itemKey: ingredientKey(item)
      )
    }

    private func renders(_ view: some View, width: CGFloat = 390, height: CGFloat = 760) -> Bool {
      ImageRenderer(content: view.frame(width: width, height: height)).cgImage != nil
    }

    @Test func doubleTapSubmissionBlocksDuplicateSendsAndUnlocksOnCompletion() async throws {
      let groceries = list(id: "g1", title: "Groceries")
      let store = InMemoryRemindersStore(authorization: .authorized, lists: [groceries])
      let entered = Mutex<(flag: Bool, waiter: CheckedContinuation<Void, Never>?)>((false, nil))
      let gate = Mutex<(released: Bool, waiters: [CheckedContinuation<Void, Never>])>((false, []))

      await store.setOnAddSuspend {
        let waiter = entered.withLock { state -> CheckedContinuation<Void, Never>? in
          state.flag = true
          let continuation = state.waiter
          state.waiter = nil
          return continuation
        }
        waiter?.resume()
        await withCheckedContinuation { continuation in
          let resumeNow = gate.withLock { state -> Bool in
            if state.released {
              return true
            }
            state.waiters.append(continuation)
            return false
          }
          if resumeNow {
            continuation.resume()
          }
        }
      }

      let service = RemindersService(
        store: store,
        preferences: InMemoryTargetListStore(initial: RemindersTargetList(groceries))
      )
      await service.refresh()

      let model = RemindersReviewModel(
        ingredients: [
          makeIngredient(quantity: Quantity(min: 250, max: nil), unit: .ml, item: "milk"),
          makeIngredient(item: "parsley", optional: true),
        ],
        recipeTitle: "Soup",
        servings: 4,
        scale: .servings(4),
        unitChoice: .asWritten,
        canRewriteIngredients: true
      )

      let firstTask = Task {
        await model.submit(using: service)
      }

      await withCheckedContinuation { continuation in
        let alreadyEntered = entered.withLock { state -> Bool in
          if state.flag {
            return true
          }
          state.waiter = continuation
          return false
        }
        if alreadyEntered {
          continuation.resume()
        }
      }

      #expect(model.isSubmitting)

      // Concurrent second tap must be ignored immediately.
      let secondTask = Task {
        await model.submit(using: service)
      }

      // Yield briefly, then release any suspended continuation(s) so a broken lock fails cleanly
      // instead of deadlocking.
      await Task.yield()
      let pendingWaiters = gate.withLock { state -> [CheckedContinuation<Void, Never>] in
        state.released = true
        let waiters = state.waiters
        state.waiters.removeAll()
        return waiters
      }
      for waiter in pendingWaiters {
        waiter.resume()
      }

      let duplicateResult = await secondTask.value
      #expect(duplicateResult == nil)

      let firstResult = await firstTask.value
      #expect(firstResult?.count == 1)
      #expect(firstResult?.listTitle == "Groceries")
      #expect(!model.isSubmitting)

      let writes = await store.recordedWrites
      #expect(writes.count == 1)
      #expect(writes[0].listID == "g1")
      #expect(writes[0].items == [ReminderPayload(title: "Milk", notes: "250 ml · Soup")])
    }

    @Test func oneOffListAndUnitChoiceNeverMutatePersistedSettingsOrUnitPreference() async throws {
      let container = try CauldronStore.container(.inMemory)
      let context = ModelContext(container)
      UnitPreference.set(.metric, preferences: [], in: context)
      #expect(UnitPreference.current(in: context) == .metric)

      let groceries = list(id: "g1", title: "Groceries")
      let hardware = list(
        id: "h1", title: "Weekend Shop", sourceID: "work", sourceTitle: "Work",
        isDefaultSource: false)
      let store = InMemoryRemindersStore(
        authorization: .authorized,
        lists: [groceries, hardware]
      )
      let prefsStore = InMemoryTargetListStore(initial: RemindersTargetList(groceries))
      let service = RemindersService(store: store, preferences: prefsStore)
      await service.refresh()

      let model = RemindersReviewModel(
        ingredients: [
          makeIngredient(quantity: Quantity(min: 250, max: nil), unit: .ml, item: "whole milk")
        ],
        recipeTitle: "Pancakes",
        servings: 4,
        scale: .servings(4),
        unitChoice: UnitPreference.current(in: context),
        canRewriteIngredients: true
      )

      #expect(model.activeList(in: service)?.id == "g1")
      model.selectOneOffList("h1", title: "Weekend Shop")
      model.unitChoice = .us

      #expect(model.activeList(in: service)?.id == "h1")
      #expect(service.savedTarget == RemindersTargetList(groceries))
      #expect(prefsStore.load() == RemindersTargetList(groceries))
      #expect(UnitPreference.current(in: context) == .metric)

      let sent = await model.submit(using: service)
      #expect(sent?.count == 1)
      #expect(sent?.listTitle == "Weekend Shop")

      let writes = await store.recordedWrites
      #expect(writes.count == 1)
      #expect(writes[0].listID == "h1")
      #expect(writes[0].items == [ReminderPayload(title: "Whole milk", notes: "1 cup · Pancakes")])
      #expect(service.savedTarget == RemindersTargetList(groceries))
      #expect(prefsStore.load() == RemindersTargetList(groceries))
      #expect(UnitPreference.current(in: context) == .metric)
    }

    @Test func snapshotIsolatesReviewFromRecipeEditsAndIgnoresCookingTicks() async throws {
      let container = try CauldronStore.container(.inMemory)
      let context = ModelContext(container)
      let recipe = RecipeRecord(title: "Dal")
      recipe.servings = 4
      recipe.ingredients = [
        makeIngredient(
          section: "Base", quantity: Quantity(min: 200, max: nil), unit: .g, item: "red lentils"),
        makeIngredient(section: "Base", item: "chili flakes", optional: true),
        makeIngredient(
          section: "Temper", quantity: Quantity(min: 1, max: nil), unit: .tbsp, item: "ghee"),
      ]
      context.insert(recipe)

      let detailState = RecipeDetailState(servings: recipe.servings)
      // Simulate user ticking off lentils and checking optional chili while cooking.
      detailState.checked = [1, 2]
      detailState.scale = .servings(8)

      let model = RemindersReviewModel(
        recipe: recipe,
        scale: detailState.scale,
        unitChoice: .asWritten
      )

      // Cooking ticks are strictly ignored; non-optional rows start checked, optional unchecked.
      #expect(model.selection.totalCount == 3)
      #expect(model.selection.selectedCount == 2)
      #expect(model.selection.isSelected(rowID: 0))
      #expect(!model.selection.isSelected(rowID: 1))
      #expect(model.selection.isSelected(rowID: 2))

      // Mutate recipe concurrently while sheet is open.
      recipe.title = "Mutated Recipe"
      recipe.ingredients = [makeIngredient(item: "water")]

      // Snapshotted rows, recipeTitle, and indices stay completely intact.
      #expect(model.selection.recipeTitle == "Dal")
      #expect(model.selection.totalCount == 3)
      let drafts = model.selection.drafts(for: .asWritten)
      #expect(
        drafts == [
          ReminderDraft(title: "Red lentils", notes: "400 g · Dal"),
          ReminderDraft(title: "Ghee", notes: "2 tbsp · Dal"),
        ]
      )
    }

    @Test func saveFailurePreservesSelectionsAndSetsInlineErrorThenAllowsRetry() async throws {
      let groceries = list(id: "g1", title: "Groceries")
      let store = InMemoryRemindersStore(
        authorization: .authorized,
        lists: [groceries],
        nextSaveError: .saveFailed
      )
      let service = RemindersService(
        store: store,
        preferences: InMemoryTargetListStore(initial: RemindersTargetList(groceries))
      )
      await service.refresh()

      let model = RemindersReviewModel(
        ingredients: [
          makeIngredient(quantity: Quantity(min: 1, max: nil), unit: .cup, item: "flour"),
          makeIngredient(item: "cinnamon", optional: true),
        ],
        recipeTitle: "Crepes",
        servings: 4,
        scale: .servings(4),
        unitChoice: .asWritten,
        canRewriteIngredients: true
      )
      model.unitChoice = .metric
      model.selection.toggle(rowID: 1)

      let failed = await model.submit(using: service)
      #expect(failed == nil)
      #expect(!model.isSubmitting)
      #expect(model.saveErrorListTitle == "Groceries")
      #expect(model.unitChoice == .metric)
      #expect(model.selection.selectedCount == 2)

      // Retry succeeds and clears saveErrorListTitle.
      let retried = await model.submit(using: service)
      #expect(retried?.count == 2)
      #expect(retried?.listTitle == "Groceries")
      #expect(model.saveErrorListTitle == nil)
      let writes = await store.recordedWrites
      #expect(writes.count == 1)
    }

    @Test func saveFailurePreservesErrorAcrossHealedListIDTransitionAndClearsOnUserChange()
      async
    {
      let groceries = list(id: "g1", title: "Groceries")
      let healedGroceries = list(id: "g2", title: "Groceries")
      let market = list(id: "m1", title: "Market")
      let store = InMemoryRemindersStore(
        authorization: .authorized,
        lists: [groceries, market],
        nextSaveError: .saveFailed
      )
      await store.setOnAddSuspend {
        // Simulate EventKit replacing the default list ID while preserving (title, sourceTitle).
        await store.setLists([healedGroceries, market])
      }
      let service = RemindersService(
        store: store,
        preferences: InMemoryTargetListStore(initial: RemindersTargetList(groceries))
      )
      await service.refresh()

      let model = RemindersReviewModel(
        ingredients: [
          makeIngredient(quantity: Quantity(min: 1, max: nil), unit: .cup, item: "flour")
        ],
        recipeTitle: "Crepes",
        servings: 4,
        scale: .servings(4),
        unitChoice: .asWritten,
        canRewriteIngredients: true
      )

      let failed = await model.submit(using: service)
      #expect(failed == nil)
      #expect(model.activeList(in: service)?.id == "g2")
      #expect(model.saveErrorListTitle == "Groceries")

      // SwiftUI's subsequent .onChange(of: activeList?.id) fires g1 -> g2; error must stay intact.
      model.handleActiveListTransition(from: "g1", to: "g2", in: service)
      #expect(model.saveErrorListTitle == "Groceries")

      // A subsequent list transition (e.g. external default change) clears the error.
      model.handleActiveListTransition(from: "g2", to: "m1", in: service)
      #expect(model.saveErrorListTitle == nil)

      // Choosing a one-off list directly also clears any active save error.
      model.saveErrorListTitle = "Groceries"
      model.selectOneOffList("m1", title: "Market")
      #expect(model.saveErrorListTitle == nil)
    }

    @Test func nonReadyAndDeletedListStatesPreventSubmissionWithoutCrashing() async {
      let groceries = list(id: "g1", title: "Groceries")
      let other = list(id: "g2", title: "Market")
      let store = InMemoryRemindersStore(authorization: .authorized, lists: [groceries, other])
      let service = RemindersService(store: store, preferences: InMemoryTargetListStore())
      await service.refresh()

      let model = RemindersReviewModel(
        ingredients: [makeIngredient(item: "oats")],
        recipeTitle: "Porridge",
        servings: 2,
        scale: .servings(2),
        unitChoice: .asWritten,
        canRewriteIngredients: true
      )

      // Unset default -> no activeList.
      #expect(model.activeList(in: service) == nil)
      #expect(await model.submit(using: service) == nil)

      // Choose one-off list, then simulate Reminders deleting it while sheet is open.
      model.selectOneOffList("g2", title: "Market")
      #expect(model.activeList(in: service)?.id == "g2")

      await store.setLists([groceries])
      await service.refresh()
      #expect(model.activeList(in: service) == nil)
      #expect(await model.submit(using: service) == nil)

      // Authorization denied -> no activeList.
      await store.setAuthorization(.denied)
      await service.refresh()
      #expect(model.activeList(in: service) == nil)
      #expect(await model.submit(using: service) == nil)
    }

    @Test func submitAccessDeniedRefreshesServiceClearsSaveErrorAndPreservesUserEdits() async {
      let groceries = list(id: "g1", title: "Groceries")
      let store = InMemoryRemindersStore(authorization: .authorized, lists: [groceries])
      let service = RemindersService(
        store: store,
        preferences: InMemoryTargetListStore(initial: RemindersTargetList(groceries))
      )
      await service.refresh()

      let model = RemindersReviewModel(
        ingredients: [
          makeIngredient(quantity: Quantity(min: 1, max: nil), unit: .cup, item: "flour"),
          makeIngredient(item: "cinnamon", optional: true),
        ],
        recipeTitle: "Crepes",
        servings: 4,
        scale: .servings(4),
        unitChoice: .asWritten,
        canRewriteIngredients: true
      )
      model.unitChoice = .metric
      model.selection.toggle(rowID: 1)

      // Revoke TCC permission mid-sheet without an explicit refresh before submit.
      await store.setAuthorization(.denied)

      let result = await model.submit(using: service)
      #expect(result == nil)
      #expect(!model.isSubmitting)
      #expect(service.authorization == .denied)
      #expect(model.activeList(in: service) == nil)
      #expect(model.saveErrorListTitle == nil)
      #expect(model.unitChoice == .metric)
      #expect(model.selection.selectedCount == 2)
    }

    @Test func submitListUnavailableRefreshesServiceToMissingAndClearsSaveError() async {
      let groceries = list(id: "g1", title: "Groceries")
      let market = list(id: "g2", title: "Market")
      let store = InMemoryRemindersStore(authorization: .authorized, lists: [groceries, market])
      let service = RemindersService(
        store: store,
        preferences: InMemoryTargetListStore(initial: RemindersTargetList(groceries))
      )
      await service.refresh()

      let model = RemindersReviewModel(
        ingredients: [
          makeIngredient(quantity: Quantity(min: 1, max: nil), unit: .cup, item: "flour"),
          makeIngredient(item: "salt", optional: true),
        ],
        recipeTitle: "Crepes",
        servings: 4,
        scale: .servings(4),
        unitChoice: .asWritten,
        canRewriteIngredients: true
      )
      model.unitChoice = .us
      model.selection.toggle(rowID: 1)

      // List becomes read-only mid-sheet before submit runs.
      await store.setLists([list(id: "g1", title: "Groceries", isWritable: false), market])

      let result = await model.submit(using: service)
      #expect(result == nil)
      #expect(!model.isSubmitting)
      #expect(service.resolution == .missing(fallbackTitle: "Groceries"))
      #expect(model.activeList(in: service) == nil)
      #expect(model.saveErrorListTitle == nil)
      #expect(model.unitChoice == .us)
      #expect(model.selection.selectedCount == 2)
    }

    @Test func submitSaveFailedWhenListDisappearsMidCommitTransitionsToMissing() async {
      let groceries = list(id: "g1", title: "Groceries")
      let market = list(id: "g2", title: "Market")
      let store = InMemoryRemindersStore(
        authorization: .authorized,
        lists: [groceries, market],
        nextSaveError: .saveFailed
      )
      await store.setOnAddSuspend {
        await store.setLists([market])
      }
      let service = RemindersService(
        store: store,
        preferences: InMemoryTargetListStore(initial: RemindersTargetList(groceries))
      )
      await service.refresh()

      let model = RemindersReviewModel(
        ingredients: [makeIngredient(item: "oats")],
        recipeTitle: "Porridge",
        servings: 2,
        scale: .servings(2),
        unitChoice: .asWritten,
        canRewriteIngredients: true
      )
      model.unitChoice = .metric

      let result = await model.submit(using: service)
      #expect(result == nil)
      #expect(!model.isSubmitting)
      #expect(service.resolution == .missing(fallbackTitle: "Groceries"))
      #expect(model.activeList(in: service) == nil)
      #expect(model.saveErrorListTitle == nil)
      #expect(model.unitChoice == .metric)
    }

    private func waitUntil(
      timeout: Duration = .seconds(2),
      _ condition: @MainActor () -> Bool
    ) async {
      let clock = ContinuousClock()
      let deadline = clock.now + timeout
      while !condition(), clock.now < deadline {
        await Task.yield()
        try? await Task.sleep(for: .milliseconds(10))
      }
    }

    @Test func notDeterminedSetupGrantsAccessThenInlineDefaultPickTransitionsToChecklist() async {
      let groceries = list(id: "g1", title: "Groceries")
      let market = list(id: "g2", title: "Market")
      let store = InMemoryRemindersStore(
        authorization: .notDetermined,
        requestGrantResult: .authorized,
        lists: [groceries, market]
      )
      let prefs = InMemoryTargetListStore()
      let service = RemindersService(store: store, preferences: prefs)
      await service.refresh()

      let model = RemindersReviewModel(
        ingredients: [
          makeIngredient(quantity: Quantity(min: 250, max: nil), unit: .ml, item: "milk"),
          makeIngredient(item: "cardamom", optional: true),
        ],
        recipeTitle: "Buns",
        servings: 12,
        scale: .servings(12),
        unitChoice: .asWritten,
        canRewriteIngredients: true
      )
      model.unitChoice = .us
      model.selection.toggle(rowID: 1)

      // Opening in .notDetermined never auto-requests access and shows setup first.
      #expect(service.authorization == .notDetermined)
      #expect(model.phase(in: service) == .setup)
      #expect(model.activeList(in: service) == nil)

      // Granting access with unset default transitions straight to the inline default picker.
      let granted = await service.requestAccess()
      #expect(granted == .authorized)
      #expect(service.resolution == .unset)
      #expect(model.phase(in: service) == .pickDefault(missingTitle: nil))

      // Picking a list saves it as this device's default and enters the checklist with edits intact.
      model.selectRecoveryList(groceries, in: service)
      #expect(service.savedTarget == RemindersTargetList(groceries))
      #expect(prefs.load() == RemindersTargetList(groceries))
      #expect(model.oneOffListID == nil)
      #expect(model.phase(in: service) == .checklist)
      #expect(model.activeList(in: service)?.id == "g1")
      #expect(model.unitChoice == .us)
      #expect(model.selection.selectedCount == 2)

      let sent = await model.submit(using: service)
      #expect(sent?.count == 2)
      #expect(sent?.listTitle == "Groceries")
    }

    @Test func deniedRestrictedEmptyListsAndMissingDefaultRecoveryTransitions() async {
      let groceries = list(id: "g1", title: "Groceries")
      let market = list(id: "g2", title: "Market")
      let model = RemindersReviewModel(
        ingredients: [
          makeIngredient(quantity: Quantity(min: 1, max: nil), unit: .cup, item: "flour"),
          makeIngredient(item: "nutmeg", optional: true),
        ],
        recipeTitle: "Cake",
        servings: 8,
        scale: .servings(8),
        unitChoice: .metric,
        canRewriteIngredients: true
      )
      model.selection.toggle(rowID: 1)

      for (auth, expectedPhase) in [
        (RemindersAuthorization.denied, RemindersReviewPhase.denied),
        (.restricted, .restricted),
      ] {
        let service = RemindersService(
          store: InMemoryRemindersStore(authorization: auth, lists: [groceries]),
          preferences: InMemoryTargetListStore()
        )
        await service.refresh()
        #expect(model.phase(in: service) == expectedPhase)
        #expect(model.activeList(in: service) == nil)
        #expect(await model.submit(using: service) == nil)
      }

      // Authorized with 0 writable lists (read-only lists do not count).
      let noListsService = RemindersService(
        store: InMemoryRemindersStore(
          authorization: .authorized,
          lists: [list(id: "ro", title: "Holidays", isWritable: false)]
        ),
        preferences: InMemoryTargetListStore()
      )
      await noListsService.refresh()
      #expect(model.phase(in: noListsService) == .noLists)
      #expect(model.activeList(in: noListsService) == nil)
      #expect(await model.submit(using: noListsService) == nil)

      // Missing default list prompts with fallbackTitle and saves the replacement as default.
      let prefs = InMemoryTargetListStore(
        initial: RemindersTargetList(
          calendarIdentifier: "gone", title: "Weekly Shop", sourceTitle: "iCloud")
      )
      let missingService = RemindersService(
        store: InMemoryRemindersStore(authorization: .authorized, lists: [groceries, market]),
        preferences: prefs
      )
      await missingService.refresh()
      #expect(model.phase(in: missingService) == .pickDefault(missingTitle: "Weekly Shop"))

      model.selectRecoveryList(market, in: missingService)
      #expect(missingService.savedTarget == RemindersTargetList(market))
      #expect(prefs.load() == RemindersTargetList(market))
      #expect(model.phase(in: missingService) == .checklist)
      #expect(model.activeList(in: missingService)?.id == "g2")
      #expect(model.unitChoice == .metric)
      #expect(model.selection.selectedCount == 2)
    }

    @Test func midSheetOneOffDeletionWarnsSpecificallyAndLeavesSettingsDefaultUntouched() async {
      let groceries = list(id: "g1", title: "Groceries")
      let costco = list(
        id: "costco",
        title: "Costco",
        sourceID: "work",
        sourceTitle: "Work",
        isDefaultSource: false
      )
      let target = list(id: "t1", title: "Target")
      let store = InMemoryRemindersStore(
        authorization: .authorized,
        lists: [groceries, costco, target]
      )
      let prefs = InMemoryTargetListStore(initial: RemindersTargetList(groceries))
      let service = RemindersService(store: store, preferences: prefs)
      service.startObserving()
      await service.refresh()

      let model = RemindersReviewModel(
        ingredients: [
          makeIngredient(quantity: Quantity(min: 200, max: nil), unit: .g, item: "oats"),
          makeIngredient(item: "raisins", optional: true),
        ],
        recipeTitle: "Granola",
        servings: 6,
        scale: .servings(6),
        unitChoice: .asWritten,
        canRewriteIngredients: true
      )
      model.unitChoice = .us
      model.selection.toggle(rowID: 1)

      model.selectOneOffList("costco", title: "Costco")
      #expect(model.phase(in: service) == .checklist)
      #expect(model.activeList(in: service)?.id == "costco")

      // Rename Costco via store change, then delete it while Groceries stays valid.
      let renamedCostco = list(
        id: "costco",
        title: "Costco Bulk",
        sourceID: "work",
        sourceTitle: "Work",
        isDefaultSource: false
      )
      await store.setLists([groceries, renamedCostco, target])
      await store.emitChange()
      await waitUntil {
        service.writableLists.first(where: { $0.id == "costco" })?.title == "Costco Bulk"
      }
      model.recordOneOffTitleIfNeeded(in: service)
      #expect(model.lastOneOffListTitle == "Costco Bulk")

      await store.setLists([groceries, target])
      await store.emitChange()
      await waitUntil { service.writableLists.count == 2 }

      // Settings default Groceries is still valid, yet the sheet MUST NOT fall back to it.
      #expect(service.resolvedList == groceries)
      #expect(service.savedTarget == RemindersTargetList(groceries))
      #expect(model.activeList(in: service) == nil)
      #expect(model.phase(in: service) == .pickOneOff(missingTitle: "Costco Bulk"))
      #expect(await model.submit(using: service) == nil)

      // Picking a replacement updates only the one-off override and leaves savedTarget intact.
      model.selectRecoveryList(target, in: service)
      #expect(model.oneOffListID == "t1")
      #expect(model.activeList(in: service)?.id == "t1")
      #expect(model.phase(in: service) == .checklist)
      #expect(service.savedTarget == RemindersTargetList(groceries))
      #expect(prefs.load() == RemindersTargetList(groceries))
      #expect(model.unitChoice == .us)
      #expect(model.selection.selectedCount == 2)

      // Even switching back to Groceries as a replacement keeps one-off isolation intact.
      model.selectOneOffList("costco-gone", title: "Costco Bulk")
      #expect(model.phase(in: service) == .pickOneOff(missingTitle: "Costco Bulk"))
      model.selectRecoveryList(groceries, in: service)
      #expect(model.oneOffListID == "g1")
      #expect(model.activeList(in: service)?.id == "g1")
      #expect(service.savedTarget == RemindersTargetList(groceries))
      #expect(prefs.load() == RemindersTargetList(groceries))
    }

    @Test func midSheetRevocationAndForegroundResumePreservesEditsAndClearsSaveError() async {
      let groceries = list(id: "g1", title: "Groceries")
      let store = InMemoryRemindersStore(
        authorization: .authorized,
        lists: [groceries],
        nextSaveError: .saveFailed
      )
      let service = RemindersService(
        store: store,
        preferences: InMemoryTargetListStore(initial: RemindersTargetList(groceries))
      )
      service.startObserving()
      await service.refresh()

      let model = RemindersReviewModel(
        ingredients: [
          makeIngredient(quantity: Quantity(min: 1, max: nil), unit: .cup, item: "sugar"),
          makeIngredient(item: "vanilla", optional: true),
        ],
        recipeTitle: "Custard",
        servings: 4,
        scale: .servings(4),
        unitChoice: .asWritten,
        canRewriteIngredients: true
      )
      model.unitChoice = .metric
      model.selection.toggle(rowID: 1)

      // Transient save failure leaves checklist open with inline error.
      #expect(await model.submit(using: service) == nil)
      #expect(model.saveErrorListTitle == "Groceries")
      #expect(model.phase(in: service) == .checklist)

      // Permission revoked via store change transitions to .denied and clears stale save error.
      await store.setAuthorization(.denied)
      await store.emitChange()
      await waitUntil { service.authorization == .denied }
      model.handlePhaseTransition(from: .checklist, to: model.phase(in: service), in: service)
      #expect(model.phase(in: service) == .denied)
      #expect(model.saveErrorListTitle == nil)
      #expect(model.unitChoice == .metric)
      #expect(model.selection.selectedCount == 2)

      // Returning to foreground re-authorizes and resumes checklist with edits intact.
      await store.setAuthorization(.authorized)
      await service.refresh()
      model.handlePhaseTransition(from: .denied, to: model.phase(in: service), in: service)
      #expect(model.phase(in: service) == .checklist)
      #expect(model.activeList(in: service)?.id == "g1")
      #expect(model.saveErrorListTitle == nil)
      #expect(model.unitChoice == .metric)
      #expect(model.selection.selectedCount == 2)

      let sent = await model.submit(using: service)
      #expect(sent?.count == 2)
      #expect(sent?.listTitle == "Groceries")

      // If commit fails with .saveFailed because permission vanished mid-commit, transition to .denied.
      await store.setNextSaveError(.saveFailed)
      await store.setOnAddSuspend {
        await store.setAuthorization(.denied)
      }
      let postRevoke = await model.submit(using: service)
      #expect(postRevoke == nil)
      #expect(model.phase(in: service) == .denied)
      #expect(model.saveErrorListTitle == nil)
      #expect(model.unitChoice == .metric)
      #expect(model.selection.selectedCount == 2)
    }

    @Test func recipeDetailEntryPointsRenderForSeededEmptyAndBanishedStates() throws {
      let container = try CauldronStore.container(.inMemory)
      let context = ModelContext(container)

      let populated = RecipeRecord(title: "Soup")
      populated.servings = 4
      populated.ingredients = [
        makeIngredient(quantity: Quantity(min: 2, max: nil), unit: .cup, item: "broth")
      ]
      context.insert(populated)

      let emptyIngredients = RecipeRecord(title: "Empty")
      context.insert(emptyIngredients)

      let banished = RecipeRecord(title: "Old Soup")
      banished.ingredients = [makeIngredient(item: "salt")]
      banished.deletedAt = Date.now
      context.insert(banished)

      let detailState = RecipeDetailState(servings: 4)
      RecipeDetailView.openReminders(for: populated, state: detailState, units: .metric)
      let initialPresentation = try #require(detailState.reminders)
      #expect(initialPresentation.model.unitChoice == .metric)
      initialPresentation.model.selectOneOffList("w1", title: "Work")
      initialPresentation.model.selection.deselectAll()

      // Simulating iPhone Duo fold/unfold: recreating RecipeDetailView with the same lifted
      // RecipeDetailState preserves the open RemindersPresentation and its user edits.
      let unfoldedView = RecipeDetailView(recipe: populated, detailState: detailState) {}
        .modelContainer(container)
        .bedrockFontSet(.geist)
      #expect(renders(unfoldedView, width: 820, height: 800))
      #expect(detailState.reminders?.id == initialPresentation.id)
      #expect(detailState.reminders?.model === initialPresentation.model)
      #expect(detailState.reminders?.model.oneOffListID == "w1")
      #expect(detailState.reminders?.model.selection.selectedCount == 0)

      #expect(RecipeDetailView.canAddToReminders(populated))
      #expect(!RecipeDetailView.canAddToReminders(emptyIngredients))
      #expect(!RecipeDetailView.canAddToReminders(banished))

      for recipe in [populated, emptyIngredients, banished] {
        for scheme in [ColorScheme.light, .dark] {
          // Narrow phone / Mac 280pt-like column and standard phone width.
          let narrow = RecipeDetailView(recipe: recipe, detailState: detailState) {}
            .modelContainer(container)
            .bedrockFontSet(.geist)
            .environment(\.colorScheme, scheme)
          #expect(renders(narrow, width: 320, height: 800), "\(recipe.title) narrow \(scheme)")

          let regular = RecipeDetailView(recipe: recipe) {}
            .modelContainer(container)
            .bedrockFontSet(.geist)
            .environment(\.colorScheme, scheme)
          #expect(renders(regular, width: 820, height: 800), "\(recipe.title) wide \(scheme)")
        }
      }

      let largeType = RecipeDetailView(recipe: populated) {}
        .modelContainer(container)
        .bedrockFontSet(.geist)
        .environment(\.dynamicTypeSize, .accessibility3)
      #expect(renders(largeType, width: 390, height: 900))
    }

    @Test func reviewSheetRendersReadyPartialReadErrorAndNonReadyStatesInBothAppearances() async {
      let groceries = list(id: "g1", title: "Groceries")
      let work = list(
        id: "w1",
        title: "Work Shop",
        sourceID: "work",
        sourceTitle: "Work",
        isDefaultSource: false
      )

      let readyStore = InMemoryRemindersStore(authorization: .authorized, lists: [groceries, work])
      let readyService = RemindersService(
        store: readyStore,
        preferences: InMemoryTargetListStore(initial: RemindersTargetList(groceries))
      )
      await readyService.refresh()

      let singleSourceService = RemindersService(
        store: InMemoryRemindersStore(authorization: .authorized, lists: [groceries]),
        preferences: InMemoryTargetListStore(initial: RemindersTargetList(groceries))
      )
      await singleSourceService.refresh()

      let notDeterminedService = RemindersService(
        store: InMemoryRemindersStore(authorization: .notDetermined),
        preferences: InMemoryTargetListStore()
      )
      await notDeterminedService.refresh()

      let deniedService = RemindersService(
        store: InMemoryRemindersStore(authorization: .denied),
        preferences: InMemoryTargetListStore()
      )
      await deniedService.refresh()

      let restrictedService = RemindersService(
        store: InMemoryRemindersStore(authorization: .restricted),
        preferences: InMemoryTargetListStore()
      )
      await restrictedService.refresh()

      let noListsService = RemindersService(
        store: InMemoryRemindersStore(authorization: .authorized, lists: []),
        preferences: InMemoryTargetListStore()
      )
      await noListsService.refresh()

      let missingService = RemindersService(
        store: InMemoryRemindersStore(authorization: .authorized, lists: [groceries]),
        preferences: InMemoryTargetListStore(
          initial: RemindersTargetList(
            calendarIdentifier: "gone", title: "Weekly Shop", sourceTitle: "iCloud")
        )
      )
      await missingService.refresh()

      let unsetService = RemindersService(
        store: InMemoryRemindersStore(authorization: .authorized, lists: [groceries, work]),
        preferences: InMemoryTargetListStore()
      )
      await unsetService.refresh()

      let ingredients = [
        makeIngredient(
          section: "Dough",
          quantity: Quantity(min: 1.5, max: nil),
          unit: .cup,
          item: "flour",
          note: "sifted",
          alt: AltMeasure(quantity: Quantity(min: 190, max: nil), unit: .g)
        ),
        makeIngredient(section: "Dough", item: "cardamom", optional: true),
      ]

      let readyModel = RemindersReviewModel(
        ingredients: ingredients,
        recipeTitle: "Buns",
        servings: 12,
        scale: .servings(12),
        unitChoice: .asWritten,
        canRewriteIngredients: true
      )

      let missingOneOffModel = RemindersReviewModel(
        ingredients: ingredients,
        recipeTitle: "Buns",
        servings: 12,
        scale: .servings(12),
        unitChoice: .asWritten,
        canRewriteIngredients: true
      )
      missingOneOffModel.selectOneOffList("costco-gone", title: "Costco")

      let partialAndErrorModel = RemindersReviewModel(
        ingredients: ingredients,
        recipeTitle: "Buns",
        servings: 12,
        scale: .multiplier(1.5),
        unitChoice: .us,
        canRewriteIngredients: false
      )
      partialAndErrorModel.saveErrorListTitle = "Groceries"
      partialAndErrorModel.selection.deselectAll()

      let cases: [(String, RemindersReviewModel, RemindersService)] = [
        ("readyMultiSource", readyModel, readyService),
        ("readySingleSource", readyModel, singleSourceService),
        ("partialAndError", partialAndErrorModel, readyService),
        ("notDetermined", readyModel, notDeterminedService),
        ("denied", readyModel, deniedService),
        ("restricted", readyModel, restrictedService),
        ("noLists", readyModel, noListsService),
        ("unsetDefault", readyModel, unsetService),
        ("missingDefaultList", readyModel, missingService),
        ("missingOneOffList", missingOneOffModel, readyService),
      ]

      for (name, model, service) in cases {
        for scheme in [ColorScheme.light, .dark] {
          let sheet = RemindersReviewSheet(model: model)
            .bedrockFontSet(.geist)
            .environment(service)
            .environment(\.colorScheme, scheme)
          #expect(renders(sheet), "\(name) in \(scheme)")
        }
      }

      for scheme in [ColorScheme.light, .dark] {
        let setup = RemindersSetupView(isRequesting: false) {}
          .bedrockFontSet(.geist)
          .environment(\.colorScheme, scheme)
        #expect(renders(setup), "setupView in \(scheme)")

        for kind in [
          RemindersRecoveryStatusView.Kind.denied,
          .restricted,
          .noLists,
        ] {
          let status = RemindersRecoveryStatusView(kind: kind)
            .bedrockFontSet(.geist)
            .environment(\.colorScheme, scheme)
          #expect(renders(status), "status \(kind) in \(scheme)")
        }

        let pickerMissingMulti = RemindersInlineListPicker(
          service: readyService,
          missingTitle: "Weekly Shop",
          isOneOffOverride: false
        ) { _ in }
        .bedrockFontSet(.geist)
        .environment(\.colorScheme, scheme)
        #expect(renders(pickerMissingMulti), "pickerMissingMulti in \(scheme)")

        let pickerUnsetSingle = RemindersInlineListPicker(
          service: singleSourceService,
          missingTitle: nil,
          isOneOffOverride: false
        ) { _ in }
        .bedrockFontSet(.geist)
        .environment(\.colorScheme, scheme)
        #expect(renders(pickerUnsetSingle), "pickerUnsetSingle in \(scheme)")
      }

      let accessible = RemindersReviewSheet(model: readyModel)
        .bedrockFontSet(.geist)
        .environment(readyService)
        .environment(\.dynamicTypeSize, .accessibility3)
      #expect(renders(accessible, width: 320, height: 844))

      let accessibleDisabled = RemindersReviewSheet(model: partialAndErrorModel)
        .bedrockFontSet(.geist)
        .environment(readyService)
        .environment(\.dynamicTypeSize, .accessibility3)
      #expect(renders(accessibleDisabled, width: 320, height: 844))

      let accessibleSetup = RemindersSetupView(isRequesting: true) {}
        .bedrockFontSet(.geist)
        .environment(\.dynamicTypeSize, .accessibility3)
      #expect(renders(accessibleSetup, width: 320, height: 700))

      let accessibleDenied = RemindersRecoveryStatusView(kind: .denied)
        .bedrockFontSet(.geist)
        .environment(\.dynamicTypeSize, .accessibility3)
      #expect(renders(accessibleDenied, width: 320, height: 700))

      for (name, service) in [("multiSource", readyService), ("singleSource", singleSourceService)]
      {
        for scheme in [ColorScheme.light, .dark] {
          let popover = RemindersTargetListPopover(
            service: service,
            activeList: groceries
          ) { _, _ in }
          .bedrockFontSet(.geist)
          .environment(\.colorScheme, scheme)
          #expect(renders(popover, width: 280, height: 320), "popover \(name) in \(scheme)")
        }
      }
    }
  }
#endif
