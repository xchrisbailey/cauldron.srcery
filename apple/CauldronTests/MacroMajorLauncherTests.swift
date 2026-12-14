import CauldronKit
import Foundation
import SwiftData
import SwiftUI
import Synchronization
import Testing

@testable import Cauldron

#if DEBUG
  /// A Macro Major that a test can install or take away, and which keeps the links it was opened
  /// with instead of leaving the app.
  private final class FakeMacroMajor: Sendable {
    let installed: Bool
    private let opened = Mutex<[URL]>([])

    init(installed: Bool) {
      self.installed = installed
    }

    var launcher: MacroMajorLauncher {
      MacroMajorLauncher(
        isAvailable: { self.installed },
        open: { url in self.opened.withLock { $0.append(url) } })
    }

    var openedLinks: [String] { opened.withLock { $0.map(\.absoluteString) } }
  }

  /// Log in Macro Major: only where Macro Major is installed, only for a live recipe with
  /// something to send, and the link it opens is the recipe's per-serving macros.
  @MainActor
  @Suite("Macro Major handoff")
  struct MacroMajorLauncherTests {
    private func savedRecipe(
      title: String = "Dal",
      macros: Macros = Macros(calories: 420, protein: 21, carbs: 60, fat: 6),
      source: MacrosSource? = .manual,
      banished: Bool = false
    ) throws -> (container: ModelContainer, recipe: RecipeRecord) {
      let container = try CauldronStore.container(.inMemory)
      let recipe = RecipeRecord(title: title)
      recipe.macros = macros
      recipe.macrosSource = source
      if banished { recipe.deletedAt = .now }
      ModelContext(container).insert(recipe)
      return (container, recipe)
    }

    @Test func anIPhoneWithoutMacroMajorOffersNothing() throws {
      let (_, recipe) = try savedRecipe()
      let fake = FakeMacroMajor(installed: false)
      #expect(!fake.launcher.offersLogging(recipe))
      fake.launcher.log(recipe)
      #expect(fake.openedLinks.isEmpty, "nothing is opened when Macro Major isn't installed")
    }

    @Test func aLiveRecipeWithMacrosOffersLogging() throws {
      let (_, recipe) = try savedRecipe()
      #expect(FakeMacroMajor(installed: true).launcher.offersLogging(recipe))
    }

    @Test func aBanishedRecipeOffersNoLogging() throws {
      let (_, recipe) = try savedRecipe(banished: true)
      let launcher = FakeMacroMajor(installed: true).launcher
      #expect(!launcher.offersLogging(recipe))
      #expect(launcher.isLoggingDisabled(recipe))
    }

    @Test func aRecipeWithNoMacrosOffersNoLogging() throws {
      for macros: Macros in [.none, Macros(calories: 0, protein: 0, carbs: 0, fat: 0)] {
        let (_, recipe) = try savedRecipe(macros: macros)
        let launcher = FakeMacroMajor(installed: true).launcher
        #expect(!launcher.offersLogging(recipe))
        #expect(launcher.isLoggingDisabled(recipe))
      }
    }

    @Test func theMenuStaysEnabledForALiveRecipeWithMacros() throws {
      let (_, recipe) = try savedRecipe()
      #expect(!FakeMacroMajor(installed: true).launcher.isLoggingDisabled(recipe))
    }

    @Test func loggingOpensTheExactLogLink() throws {
      let (_, recipe) = try savedRecipe()
      let fake = FakeMacroMajor(installed: true)
      fake.launcher.log(recipe)
      #expect(
        fake.openedLinks
          == [
            "macromajor://log?name=Dal&calories=420&protein=21&carbs=60&fat=6&source=cauldron"
          ])
    }

    @Test func anEstimatedRecipeSaysItsNumbersAreEstimated() throws {
      let (_, recipe) = try savedRecipe(macros: Macros(calories: 420), source: .estimated)
      let fake = FakeMacroMajor(installed: true)
      fake.launcher.log(recipe)
      #expect(
        fake.openedLinks == [
          "macromajor://log?name=Dal&calories=420&source=cauldron&estimated=true"
        ])
    }

    @Test func aPageRecipeDoesNotClaimToBeAnEstimate() throws {
      let (_, recipe) = try savedRecipe(macros: Macros(calories: 420), source: .page)
      let fake = FakeMacroMajor(installed: true)
      fake.launcher.log(recipe)
      #expect(fake.openedLinks == ["macromajor://log?name=Dal&calories=420&source=cauldron"])
    }

    @Test func loggingABanishedRecipeOpensNothing() throws {
      let (_, recipe) = try savedRecipe(banished: true)
      let fake = FakeMacroMajor(installed: true)
      fake.launcher.log(recipe)
      #expect(fake.openedLinks.isEmpty)
    }

    @Test func loggingARecipeWithNothingToSendOpensNothing() throws {
      let (_, recipe) = try savedRecipe(macros: .none)
      let fake = FakeMacroMajor(installed: true)
      fake.launcher.log(recipe)
      #expect(fake.openedLinks.isEmpty)
    }

    @Test func testPreviewsAndTheMacHaveNoMacroMajor() {
      #expect(!MacroMajorLauncher.unavailable.isAvailable())
      #expect(!EnvironmentValues().macroMajor.isAvailable())
      #expect(!MacroMajorLauncher.forLaunch(mode: .inMemory).isAvailable())
      #expect(!MacroMajorLauncher.forLaunch(mode: .unavailable).isAvailable())
      #if os(macOS)
        #expect(!MacroMajorLauncher.forLaunch(mode: .local).isAvailable())
        #expect(!MacroMajorLauncher.forLaunch(mode: .synced).isAvailable())
      #endif
    }

    @Test func theMacrosCardAndRecipePageRenderWithAndWithoutMacroMajor() throws {
      let (container, recipe) = try savedRecipe()
      for installed in [true, false] {
        let launcher = FakeMacroMajor(installed: installed).launcher
        for scheme in [ColorScheme.light, .dark] {
          let card = RecipeMacrosSection(recipe: recipe)
            .environment(\.macroMajor, launcher)
            .environment(\.colorScheme, scheme)
            .frame(width: 390, height: 260)
          #expect(ImageRenderer(content: card).cgImage != nil, "card, installed: \(installed)")

          let page = RecipeDetailView(recipe: recipe) {}
            .environment(\.macroMajor, launcher)
            .environment(\.colorScheme, scheme)
            .modelContainer(container)
            .frame(width: 390, height: 800)
          #expect(ImageRenderer(content: page).cgImage != nil, "page, installed: \(installed)")
        }
      }
    }

    @Test func theMacrosCardRendersAtAccessibilityTextSize() throws {
      let (_, recipe) = try savedRecipe(title: "Slow-roasted tomato and saffron dal")
      let card = RecipeMacrosSection(recipe: recipe)
        .environment(\.macroMajor, FakeMacroMajor(installed: true).launcher)
        .environment(\.dynamicTypeSize, .accessibility3)
        .frame(width: 390, height: 400)
      #expect(ImageRenderer(content: card).cgImage != nil)
    }
  }
#endif
