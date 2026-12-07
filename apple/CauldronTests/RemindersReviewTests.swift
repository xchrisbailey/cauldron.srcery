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
      detailState.showingReminders = true
      #expect(detailState.showingReminders)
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
        ("missingList", readyModel, missingService),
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

      let accessible = RemindersReviewSheet(model: readyModel)
        .bedrockFontSet(.geist)
        .environment(readyService)
        .environment(\.dynamicTypeSize, .accessibility3)
      #expect(renders(accessible, width: 390, height: 844))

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
