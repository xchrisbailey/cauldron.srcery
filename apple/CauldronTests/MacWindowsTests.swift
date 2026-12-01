import CauldronKit
import SwiftData
import SwiftUI
import Testing

@testable import Cauldron
@testable import CauldronImports

/// A recipe in its own window, and the Mac layouts at a wide window.
@MainActor
@Suite("Mac windows")
struct MacWindowsTests {
  private func context() throws -> ModelContext {
    ModelContext(try CauldronStore.container(.inMemory))
  }

  private func recipe(
    _ title: String, servings: Int? = 4, in context: ModelContext
  ) -> RecipeRecord {
    let record = RecipeRecord(title: title)
    record.servings = servings
    context.insert(record)
    return record
  }

  // MARK: The recipe window

  @Test func theWindowOpensItsRecipeAndFollowsItBeingBanishedAndRestored() throws {
    let context = try context()
    let soup = recipe("Soup", in: context)
    let other = recipe("Stew", in: context)
    let all = [soup, other]
    guard case .open(let found) = RecipeWindowState.resolve(soup.id, in: all) else {
      Issue.record("expected the recipe")
      return
    }
    #expect(found === soup)

    RecipeLibrary.banish(soup)
    guard case .banished(let gone) = RecipeWindowState.resolve(soup.id, in: all) else {
      Issue.record("expected a banished recipe")
      return
    }
    #expect(gone === soup)
    if case .open = RecipeWindowState.resolve(other.id, in: all) {
    } else {
      Issue.record("banishing one recipe left the other alone")
    }

    RecipeLibrary.restore(soup)
    if case .open = RecipeWindowState.resolve(soup.id, in: all) {
    } else {
      Issue.record("expected the recipe back")
    }
  }

  @Test func aRecipeThatIsntThereReadsAsMissing() throws {
    let context = try context()
    let soup = recipe("Soup", in: context)
    if case .missing = RecipeWindowState.resolve(UUID(), in: [soup]) {
    } else {
      Issue.record("an unknown id is missing")
    }
    if case .missing = RecipeWindowState.resolve(soup.id, in: []) {
    } else {
      Issue.record("a purged recipe is missing")
    }
  }

  @Test func theRequestSurvivesBeingSavedWithTheWindow() throws {
    let request = RecipeWindowRequest(recipeID: UUID())
    let data = try JSONEncoder().encode(request)
    #expect(try JSONDecoder().decode(RecipeWindowRequest.self, from: data) == request)
  }

  #if DEBUG
    private func seeded() throws -> (container: ModelContainer, recipes: [RecipeRecord]) {
      let container = try CauldronStore.container(.inMemory)
      let context = ModelContext(container)
      try DebugSeed.populate(context, today: DebugSeed.today())
      return (container, try context.fetch(FetchDescriptor<RecipeRecord>()))
    }

    private func draws(_ view: some View, width: CGFloat, height: CGFloat) -> Bool {
      ImageRenderer(content: view.frame(width: width, height: height)).cgImage != nil
    }

    @Test func theWindowDrawsARecipeABanishedOneAndAMissingOne() throws {
      let (container, recipes) = try seeded()
      let soup = try #require(recipes.first)
      for scheme in [ColorScheme.light, .dark] {
        let live = RecipeWindow(request: RecipeWindowRequest(recipeID: soup.id))
          .modelContainer(container).environment(\.colorScheme, scheme)
        #expect(draws(live, width: 920, height: 800), "open in \(scheme)")
        let missing = RecipeWindow(request: RecipeWindowRequest(recipeID: UUID()))
          .modelContainer(container).environment(\.colorScheme, scheme)
        #expect(draws(missing, width: 920, height: 800), "missing in \(scheme)")
      }
      RecipeLibrary.banish(soup)
      let banished = RecipeWindow(request: RecipeWindowRequest(recipeID: soup.id))
        .modelContainer(container)
      #expect(draws(banished, width: 920, height: 800))
    }

    @Test func theRecipePageDrawsInItsOwnWindow() throws {
      let (container, recipes) = try seeded()
      for recipe in recipes {
        let view = RecipeDetailView(recipe: recipe, inOwnWindow: true) {}
          .modelContainer(container)
        #expect(draws(view, width: 920, height: 800), "\(recipe.title)")
      }
    }

    @Test func theScreensDrawAtAWideMacWindow() throws {
      let (container, _) = try seeded()
      let sync = SyncStatusModel(account: FakeICloudAccount(.synced))
      for scheme in [ColorScheme.light, .dark] {
        let settings = SettingsView()
          .environment(sync).environment(RecipeAIService.offline()).modelContainer(container)
        let recipes = RecipesRoot().modelContainer(container)
        let all: [AnyView] = [AnyView(settings), AnyView(recipes)]
        for (index, view) in all.enumerated() {
          #expect(
            draws(view.environment(\.colorScheme, scheme), width: 1400, height: 900),
            "screen \(index) in \(scheme)")
        }
      }
    }
  #endif
}
