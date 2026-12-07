import CauldronKit
import Foundation
import SwiftData
import SwiftUI
import Testing

@testable import Cauldron
@testable import CauldronImports

private let goodAnswer = ScriptedTransport.Reply.status(200, answer(macrosJSON))
private let badAnswer = ScriptedTransport.Reply.status(200, answer(#"{"nope":1}"#))

@MainActor
private func shakshuka(
  in context: ModelContext, lines: [String] = ["6 large eggs"]
) -> RecipeRecord {
  let recipe = RecipeRecord(title: "Shakshuka")
  recipe.servings = 4
  recipe.ingredients = lines.map {
    Ingredient(
      section: nil, quantity: nil, unit: nil, item: $0, note: nil, optional: false, alt: nil,
      original: $0, itemKey: $0)
  }
  context.insert(recipe)
  return recipe
}

/// Estimate macros on the recipe page, and the moments the app runs what waits.
@MainActor
@Suite("Estimating a recipe's macros")
struct RecipeEstimateTests {
  private let container: ModelContainer
  private var context: ModelContext { container.mainContext }

  init() throws {
    container = try CauldronStore.container(.inMemory)
  }

  private func jobs() throws -> [AIJobRecord] {
    try context.fetch(FetchDescriptor<AIJobRecord>())
  }

  // MARK: The button

  @Test func withAKeyTheButtonFillsTheMacrosAsAnEstimate() async throws {
    let recipe = shakshuka(in: context)
    #expect(RecipeMacroEstimates.state(of: recipe) == .idle)
    let (ai, transport, _) = service([goodAnswer])
    await RecipeMacroEstimates.estimate(recipe, in: context, using: ai)
    #expect(recipe.macros == estimatedMacros)
    #expect(recipe.macrosSource == .estimated)
    #expect(!recipe.macrosPending)
    #expect(try jobs().isEmpty)
    #expect(RecipeMacroEstimates.state(of: recipe) == .hidden)
    #expect(transport.requests.count == 1)
  }

  @Test(arguments: [MacrosSource.manual, .page])
  func theCooksAndThePagesNumbersAreNeverEstimatedOver(source: MacrosSource) async throws {
    let recipe = shakshuka(in: context)
    // Gaps and all: the numbers stand as they are.
    recipe.macros = Macros(calories: 500, protein: nil, carbs: nil, fat: nil)
    recipe.macrosSource = source
    #expect(RecipeMacroEstimates.state(of: recipe) == .hidden)
    let (ai, transport, _) = service([goodAnswer])
    await RecipeMacroEstimates.estimate(recipe, in: context, using: ai)
    #expect(recipe.macros == Macros(calories: 500, protein: nil, carbs: nil, fat: nil))
    #expect(recipe.macrosSource == source)
    #expect(!recipe.macrosPending)
    #expect(try jobs().isEmpty)
    #expect(transport.requests.isEmpty)
  }

  @Test func anEstimateWithGapsCanBeAskedForAgain() {
    let recipe = shakshuka(in: context)
    recipe.macros = Macros(calories: 300, protein: nil, carbs: nil, fat: nil)
    recipe.macrosSource = .estimated
    #expect(RecipeMacroEstimates.state(of: recipe) == .idle)
    recipe.macros = estimatedMacros
    #expect(RecipeMacroEstimates.state(of: recipe) == .hidden)
  }

  @Test func withNoNetworkTheEstimateWaitsAndIsNeverGuessed() async throws {
    let recipe = shakshuka(in: context)
    let (ai, _, _) = service([.offline], onDevice: true)
    await RecipeMacroEstimates.estimate(recipe, in: context, using: ai)
    #expect(RecipeMacroEstimates.state(of: recipe) == .waiting)
    #expect(recipe.macrosPending && recipe.macros == .none)
    #expect(try jobs().map(\.status) == [.waiting])
  }

  @Test func withoutAKeyItWaitsAndTheStatusSaysWhy() async throws {
    let recipe = shakshuka(in: context)
    let (ai, transport, _) = service(key: nil, [])
    await RecipeMacroEstimates.estimate(recipe, in: context, using: ai)
    #expect(RecipeMacroEstimates.state(of: recipe) == .waiting)
    #expect(recipe.macrosPending && recipe.macros == .none)
    #expect(ai.status == .missingKey && ai.status.needsAttention)
    #expect(transport.requests.isEmpty)
  }

  @Test func oneBadAnswerShowsAsFailedAndPressingAgainFillsIn() async throws {
    let recipe = shakshuka(in: context)
    let (ai, _, _) = service([badAnswer, goodAnswer])
    await RecipeMacroEstimates.estimate(recipe, in: context, using: ai)
    #expect(RecipeMacroEstimates.state(of: recipe) == .failed)
    #expect(!recipe.macrosPending && recipe.macros == .none)
    #expect(try jobs().map(\.status) == [.failed])

    await RecipeMacroEstimates.estimate(recipe, in: context, using: ai)
    #expect(recipe.macros == estimatedMacros && recipe.macrosSource == .estimated)
    #expect(RecipeMacroEstimates.state(of: recipe) == .hidden)
    // The failed job was replaced, not left beside the new one.
    #expect(try jobs().isEmpty)
  }

  /// Bad answers are tried three times across drains and then given up on. After that no drain
  /// asks again, even for a recipe still marked waiting by another device or by 0.3.x: only the
  /// cook's tap does.
  @Test func aRecipeThatGaveUpIsNeverAskedAgainUntilTheCookTaps() async throws {
    let recipe = shakshuka(in: context)
    AIJobQueue.enqueueMacros(for: recipe, in: context)
    let (ai, transport, _) = service([badAnswer, badAnswer, badAnswer, goodAnswer])
    let start = Date.now
    for step in 0..<6 {
      let now = start.addingTimeInterval(Double(step) * (AIJobQueue.retryBackoff + 1))
      await AIJobQueue.drain(in: context, using: ai.estimator, now: now)
    }
    #expect(transport.requests.count == 3)
    #expect(try jobs().map(\.status) == [.failed])
    #expect(RecipeMacroEstimates.state(of: recipe) == .failed)

    // Marked waiting elsewhere, with only the failed job here.
    recipe.macrosPending = true
    try context.save()
    for step in 6..<9 {
      let now = start.addingTimeInterval(Double(step) * (AIJobQueue.retryBackoff + 1))
      await AIJobQueue.drain(in: context, using: ai.estimator, now: now)
    }
    #expect(transport.requests.count == 3)
    #expect(try jobs().map(\.status) == [.failed])
    #expect(RecipeMacroEstimates.state(of: recipe) == .failed)
    #expect(!RecipeMacroEstimates.isMissingMacros(recipe))

    // The cook's tap starts a fresh job, which runs.
    await RecipeMacroEstimates.estimate(recipe, in: context, using: ai)
    #expect(transport.requests.count == 4)
    #expect(recipe.macros == estimatedMacros && !recipe.macrosPending)
    #expect(try jobs().isEmpty)
  }

  @Test func aBanishedRecipeOrOneWithNoIngredientsOffersNothing() async throws {
    let empty = shakshuka(in: context, lines: [])
    let banished = shakshuka(in: context)
    banished.deletedAt = .now
    let (ai, transport, _) = service([goodAnswer])
    for recipe in [empty, banished] {
      #expect(RecipeMacroEstimates.state(of: recipe) == .hidden)
      await RecipeMacroEstimates.estimate(recipe, in: context, using: ai)
      #expect(!recipe.macrosPending)
    }
    #expect(try jobs().isEmpty)
    #expect(transport.requests.isEmpty)
  }

  // MARK: What runs the queue

  @Test func savingAKeyRunsWhatWaited() async throws {
    let recipe = shakshuka(in: context)
    let (ai, _, keys) = service(key: nil, [goodAnswer])
    await RecipeMacroEstimates.estimate(recipe, in: context, using: ai)
    #expect(recipe.macrosPending)

    let drained = try #require(AIQueueRunner.saveKey("new-key", in: context, ai: ai))
    #expect(keys.key() == "new-key")
    #expect(await drained.value == 1)
    #expect(recipe.macros == estimatedMacros && !recipe.macrosPending)
  }

  @Test func aKeyTheKeychainRefusesRunsNothing() throws {
    let keys = MemoryKeyStore(nil, failsToSave: true)
    let ai = RecipeAIService(
      keys: keys,
      client: CloudRecipeAI(provider: .gemini, keys: keys, transport: NoTransport()) { "m" },
      onDevice: nil)
    #expect(AIQueueRunner.saveKey("abc", in: context, ai: ai) == nil)
  }

  // MARK: Settings

  @Test func settingsEstimatesEveryRecipeWithNoMacrosAndNothingWaiting() async throws {
    let plain = shakshuka(in: context)
    let typed = shakshuka(in: context)
    typed.macros = Macros(calories: 500, protein: nil, carbs: nil, fat: nil)
    typed.macrosSource = .manual
    let empty = shakshuka(in: context, lines: [])
    let banished = shakshuka(in: context)
    banished.deletedAt = .now
    let waiting = shakshuka(in: context)
    AIJobQueue.enqueueMacros(for: waiting, in: context)
    let gaveUp = shakshuka(in: context)
    AIJobQueue.enqueueMacros(for: gaveUp, in: context)
    gaveUp.aiJobs?.first?.status = .failed
    gaveUp.macrosPending = false
    try context.save()
    #expect(!RecipeMacroEstimates.everyRecipeHasMacros([plain, typed, empty, banished, waiting]))

    #expect(RecipeMacroEstimates.requestAllMissing(in: context) == 1)
    #expect(plain.macrosPending)
    #expect(AIJobQueue.macroJobs(of: plain).count == 1)
    #expect(AIJobQueue.macroJobs(of: waiting).count == 1)
    #expect(AIJobQueue.macroJobs(of: gaveUp).map(\.status) == [.failed])
    for recipe in [typed, empty, banished] { #expect(recipe.aiJobs?.isEmpty ?? true) }
    #expect(AIJobQueue.waitingCount(in: context) == 2)
    // Asking again queues nothing more.
    #expect(RecipeMacroEstimates.requestAllMissing(in: context) == 0)

    let (ai, _, _) = service([goodAnswer, goodAnswer])
    #expect(await AIQueueRunner.start(in: context, using: ai.estimator).value == 2)
    #expect(plain.macros == estimatedMacros && plain.macrosSource == .estimated)
    #expect(typed.macros.calories == 500 && typed.macrosSource == .manual)
    #expect(gaveUp.macros == .none && RecipeMacroEstimates.state(of: gaveUp) == .failed)
    #expect(AIJobQueue.waitingCount(in: context) == 0)
    #expect(!RecipeMacroEstimates.everyRecipeHasMacros([plain, gaveUp]))
    #expect(RecipeMacroEstimates.everyRecipeHasMacros([plain, typed, empty, banished, waiting]))
  }

  /// The waiting line reads the same jobs the queue runs: recipe estimates that haven't given
  /// up. The retired Tracker's meal estimates are never counted, whatever their state.
  @Test func settingsCountsOnlyWaitingRecipeEstimates() throws {
    let recipe = shakshuka(in: context)
    AIJobQueue.enqueueMacros(for: recipe, in: context)
    let failed = shakshuka(in: context)
    AIJobQueue.enqueueMacros(for: failed, in: context)
    failed.aiJobs?.first?.status = .failed
    for status in AIJobStatus.allCases {
      let meal = AIJobRecord(kind: .mealEstimate)
      meal.status = status
      context.insert(meal)
    }
    let unknown = AIJobRecord()
    unknown.kindRaw = "somethingNewer"
    context.insert(unknown)
    try context.save()

    let waiting = try context.fetch(AIJobQueue.waitingJobs())
    #expect(waiting.map(\.recipe?.id) == [recipe.id])
    #expect(AIJobQueue.waitingCount(in: context) == 1)
  }

  @Test func theSettingsSectionRendersWithEstimatesWaitingAndMissing() throws {
    _ = shakshuka(in: context)
    let waiting = shakshuka(in: context)
    AIJobQueue.enqueueMacros(for: waiting, in: context)
    context.insert(AIJobRecord(kind: .mealEstimate))
    try context.save()
    for wording in Wording.allCases {
      for scheme in [ColorScheme.light, .dark] {
        let view = Form { AIQuotaSection() }
          .environment(RecipeAIService.offline(key: "abc"))
          .environment(\.wording, wording)
          .environment(\.colorScheme, scheme)
          .modelContainer(container)
          .frame(width: 390, height: 900)
        #expect(ImageRenderer(content: view).cgImage != nil)
      }
    }
  }

  @Test func theAppDrainRunsWhatWaitedOnceTheNetworkIsBack() async throws {
    // What the app runs when it comes forward and when the network returns.
    let recipe = shakshuka(in: context)
    let (ai, _, _) = service([.offline, goodAnswer])
    await RecipeMacroEstimates.estimate(recipe, in: context, using: ai)
    #expect(recipe.macrosPending)
    #expect(await AIQueueRunner.drain(in: context, using: ai.estimator) == 1)
    #expect(recipe.macros == estimatedMacros && recipe.macrosSource == .estimated)
  }
}

@MainActor
@Suite("Recipe macros on screen")
struct RecipeMacrosViewTests {
  private func renders(_ view: some View, width: CGFloat = 390) -> Bool {
    [ColorScheme.light, .dark].allSatisfy { scheme in
      let view = view.environment(\.colorScheme, scheme).frame(width: width, height: 900)
      return ImageRenderer(content: view).cgImage != nil
    }
  }

  @Test func aCardShowsTheMacroLineAndSaysItAloud() throws {
    let container = try CauldronStore.container(.inMemory)
    let recipe = shakshuka(in: container.mainContext)
    #expect(RecipeCardInfo(recipe).macros == nil)
    recipe.macros = Macros(calories: 420, protein: 32, carbs: 30, fat: 18)
    let line = try #require(RecipeCardInfo(recipe).macros)
    #expect(line.text == "420 kcal · 32P · 18F · 30C")
    #expect(line.label == "Per serving: 420 kcal, 32 g protein, 18 g fat, 30 g carbs")
    #expect(renders(RecipeCardView(recipe: recipe).modelContainer(container)))
  }

  @Test func thePageRendersEveryEstimateStateInBothAppearances() throws {
    let container = try CauldronStore.container(.inMemory)
    let context = container.mainContext
    let ready = RecipeAIService.offline(key: "abc")
    let noKey = RecipeAIService.offline()

    let idle = shakshuka(in: context)
    let waiting = shakshuka(in: context)
    AIJobQueue.enqueueMacros(for: waiting, in: context)
    let estimated = shakshuka(in: context)
    estimated.macros = estimatedMacros
    estimated.macrosSource = .estimated
    let typed = shakshuka(in: context)
    typed.macros = Macros(calories: 500, protein: nil, carbs: nil, fat: nil)
    typed.macrosSource = .manual
    let failed = shakshuka(in: context)
    AIJobQueue.enqueueMacros(for: failed, in: context)
    failed.aiJobs?.first?.status = .failed
    failed.macrosPending = false

    #expect(RecipeMacroEstimates.state(of: idle) == .idle)
    #expect(RecipeMacroEstimates.state(of: waiting) == .waiting)
    #expect(RecipeMacroEstimates.state(of: estimated) == .hidden)
    #expect(RecipeMacroEstimates.state(of: typed) == .hidden)
    #expect(RecipeMacroEstimates.state(of: failed) == .failed)
    for recipe in [idle, waiting, estimated, typed, failed] {
      for ai in [ready, noKey] {
        for width in [390.0, 1000.0] {
          let page = RecipeDetailView(recipe: recipe) {}
            .environment(ai)
            .modelContainer(container)
          #expect(renders(page, width: width), "\(recipe.macros) at \(width)")
        }
      }
    }
    // Without an AI service the numbers still show, with no button.
    #expect(renders(RecipeDetailView(recipe: estimated) {}.modelContainer(container)))
  }

  @Test func theEditorShowsTheMacroFieldsAndTheirProblems() throws {
    let container = try CauldronStore.container(.inMemory)
    let recipe = shakshuka(in: container.mainContext)
    recipe.macros = estimatedMacros
    var draft = RecipeDraft(recipe)
    #expect(draft.calories == "310" && draft.fat == "19")
    draft.protein = "lots"
    let form = RecipeEditorForm(
      draft: .constant(draft), recipe: recipe, errors: draft.validate(), couldntSave: false
    )
    .modelContainer(container)
    #expect(draft.validate()[.protein] != nil)
    #expect(renders(form))
  }
}

/// Estimate macros in the editor: from the ingredients as typed, into the draft, stored only on
/// Save. With the AI out of reach, Save queues the estimate for the saved recipe.
@MainActor
@Suite("Estimating in the editor")
struct EditorEstimateTests {
  private let container: ModelContainer
  private var context: ModelContext { container.mainContext }

  init() throws {
    container = try CauldronStore.container(.inMemory)
  }

  private func jobs() throws -> [AIJobRecord] {
    try context.fetch(FetchDescriptor<AIJobRecord>())
  }

  private func body(_ request: URLRequest?) -> String {
    String(decoding: request?.httpBody ?? Data(), as: UTF8.self)
  }

  private func draft(lines: [String]) -> RecipeDraft {
    var draft = RecipeDraft()
    draft.title = "Shakshuka"
    draft.servings = "4"
    draft.ingredients = lines.map { .line($0) }
    return draft
  }

  @Test func itEstimatesFromTheIngredientsAsEditedAndSavesThemAsAnEstimate() async throws {
    let saved = shakshuka(in: context)
    var draft = RecipeDraft(saved)
    draft.ingredients = [.line("2 cups lentils"), .heading("Sauce"), .line("1 can tomatoes")]
    let (ai, transport, _) = service([goodAnswer])

    let outcome = await RecipeMacroEstimates.estimate(draft.estimateInput, using: ai)
    draft.apply(outcome)
    #expect(outcome == .filled(estimatedMacros))
    let sent = body(transport.requests.last)
    #expect(sent.contains("- 2 cups lentils\\n- 1 can tomatoes"))
    #expect(!sent.contains("6 large eggs") && !sent.contains("Sauce"))
    #expect(draft.calories == "310" && draft.protein == "17")
    #expect(draft.review.contains(.macros))
    // Nothing is stored until Save.
    #expect(saved.macros == .none && !saved.macrosPending)
    #expect(try jobs().isEmpty)

    try RecipeSaver.save(draft, into: saved, context: context)
    #expect(saved.macros == estimatedMacros)
    #expect(saved.macrosSource == .estimated)
    #expect(try jobs().isEmpty)
  }

  /// Asking in the editor is the cook's choice, so its estimate replaces the numbers the editor
  /// opened with (here their own) and is saved as an estimate.
  @Test func anEstimateOverStoredNumbersSavesAsAnEstimate() async throws {
    let saved = shakshuka(in: context)
    saved.macros = Macros(calories: 500, protein: nil, carbs: nil, fat: nil)
    saved.macrosSource = .manual
    var draft = RecipeDraft(saved)
    #expect(draft.storedMacros == saved.macros)
    let (ai, _, _) = service([goodAnswer])
    draft.apply(await RecipeMacroEstimates.estimate(draft.estimateInput, using: ai))
    try RecipeSaver.save(draft, into: saved, context: context)
    #expect(saved.macros == estimatedMacros && saved.macrosSource == .estimated)
  }

  @Test func changingAnEstimatedNumberByHandMakesTheNumbersManual() async throws {
    var draft = draft(lines: ["6 large eggs"])
    let (ai, _, _) = service([goodAnswer])
    draft.apply(await RecipeMacroEstimates.estimate(draft.estimateInput, using: ai))
    draft.protein = "25"
    let saved = try RecipeSaver.save(draft, into: nil, context: context)
    #expect(saved.macros.protein == 25)
    #expect(saved.macrosSource == .manual)
  }

  @Test func closingTheEditorWithoutSavingLeavesNothingBehind() async throws {
    let saved = shakshuka(in: context)
    var draft = RecipeDraft(saved)
    let (offline, _, _) = service([.offline])
    draft.apply(await RecipeMacroEstimates.estimate(draft.estimateInput, using: offline))
    #expect(draft.estimateOnSave)
    #expect(try jobs().isEmpty)
    #expect(!saved.macrosPending && saved.macros == .none)
  }

  @Test func withTheAIOutOfReachSavingQueuesTheEstimateForTheSavedIngredients() async throws {
    var draft = draft(lines: ["3 eggs", "1 tbsp butter"])
    let (ai, transport, _) = service([.offline, goodAnswer], onDevice: true)
    let outcome = await RecipeMacroEstimates.estimate(draft.estimateInput, using: ai)
    draft.apply(outcome)
    #expect(outcome == .queued)
    #expect(draft.typedMacros == .none)

    let saved = try RecipeSaver.save(draft, into: nil, context: context)
    #expect(try jobs().isEmpty)
    #expect(RecipeMacroEstimates.queueAfterSave(of: draft, saved: saved, in: context))
    #expect(saved.macrosPending && saved.macros == .none)
    #expect(try jobs().count == 1)

    await AIJobQueue.drain(in: context, using: ai.estimator)
    #expect(saved.macros == estimatedMacros && saved.macrosSource == .estimated)
    #expect(body(transport.requests.last).contains("- 3 eggs\\n- 1 tbsp butter"))
  }

  @Test func numbersTypedAfterAQueuedAskStandInForTheEstimate() async throws {
    var draft = draft(lines: ["3 eggs"])
    let (ai, _, _) = service([.offline])
    draft.apply(await RecipeMacroEstimates.estimate(draft.estimateInput, using: ai))
    draft.calories = "400"
    let saved = try RecipeSaver.save(draft, into: nil, context: context)
    #expect(!RecipeMacroEstimates.queueAfterSave(of: draft, saved: saved, in: context))
    #expect(!saved.macrosPending)
    #expect(saved.macrosSource == .manual)
    #expect(try jobs().isEmpty)
  }

  @Test func itNeedsAnIngredientToEstimateFrom() async throws {
    var draft = draft(lines: [])
    draft.ingredients = [.heading("Sauce"), .line("   ")]
    #expect(draft.estimateInput == nil)
    let (ai, transport, _) = service([goodAnswer])
    #expect(
      await RecipeMacroEstimates.estimate(draft.estimateInput, using: ai) == .needsIngredients)
    #expect(transport.requests.isEmpty)
  }

  @Test func aBadAnswerOrAnEmptyOneLeavesTheDraftAsItWas() async throws {
    var draft = draft(lines: ["3 eggs"])
    draft.calories = "123"
    let before = draft
    let empty = #"{"servings":null,"calories":null,"protein":null,"carbs":null,"fat":null}"#
    let (ai, _, _) = service([badAnswer, .status(200, answer(empty))])
    for _ in 0..<2 {
      let outcome = await RecipeMacroEstimates.estimate(draft.estimateInput, using: ai)
      #expect(outcome == .failed)
      draft.apply(outcome)
    }
    #expect(draft == before)
  }

  @Test func theAskIsHeldToTheWebsLimits() {
    var draft = RecipeDraft()
    draft.title = "  Eggs  "
    draft.servings = "5000"
    draft.setIngredientText(draft.ingredients[0].id, String(repeating: "z", count: 1500))
    let input = draft.estimateInput
    #expect(input?.title == "Eggs")
    #expect(input?.servings == nil)
    #expect(input?.ingredients.first?.count == RecipeLimits.line)
  }

  /// A new recipe's kept draft carries the estimate and the queued ask through a relaunch, and
  /// one kept by 0.4.x, before either existed, still reads.
  @Test func aKeptDraftKeepsTheEstimateAndOldOnesStillRead() throws {
    var draft = draft(lines: ["3 eggs"])
    draft.fill(withEstimate: estimatedMacros)
    draft.estimateOnSave = true
    let back = try JSONDecoder().decode(
      KeptDraft.self, from: JSONEncoder().encode(KeptDraft(draft))
    ).draft
    #expect(back.estimatedMacros == estimatedMacros && back.estimateOnSave)

    var object = try #require(
      try JSONSerialization.jsonObject(with: JSONEncoder().encode(KeptDraft(draft)))
        as? [String: Any])
    object["estimatedMacros"] = nil
    object["estimateOnSave"] = nil
    let old = try JSONDecoder().decode(
      KeptDraft.self, from: JSONSerialization.data(withJSONObject: object))
    #expect(old.draft.estimatedMacros == nil && !old.draft.estimateOnSave)
    #expect(old.draft.typedMacros == estimatedMacros)
  }

  @Test func theEditorRendersItsEstimateStatesInBothAppearances() throws {
    let container = try CauldronStore.container(.inMemory)
    var queued = RecipeDraft()
    queued.estimateOnSave = true
    var estimated = RecipeDraft()
    estimated.fill(withEstimate: estimatedMacros)
    let cases: [(RecipeDraft, Bool, CopyString?)] = [
      (RecipeDraft(), false, nil), (RecipeDraft(), true, nil), (queued, false, nil),
      (estimated, false, nil), (RecipeDraft(), false, Copy.editor.divineFailed),
    ]
    for ai in [RecipeAIService.offline(key: "abc"), .offline()] {
      for (draft, estimating, message) in cases {
        for scheme in [ColorScheme.light, .dark] {
          let view = RecipeEditorForm(
            draft: .constant(draft), recipe: nil, errors: nil, couldntSave: false,
            estimating: estimating, estimateMessage: message
          )
          .environment(ai)
          .modelContainer(container)
          .environment(\.colorScheme, scheme)
          .frame(width: 390, height: 900)
          #expect(ImageRenderer(content: view).cgImage != nil)
        }
      }
    }
  }
}
