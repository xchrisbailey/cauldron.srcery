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
