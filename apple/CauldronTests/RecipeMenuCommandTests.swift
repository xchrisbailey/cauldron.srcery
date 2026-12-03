import CauldronKit
import Testing

@testable import Cauldron

/// The Recipe menu's Duplicate and Print.
@MainActor
@Suite("Recipe menu: duplicate and print")
struct RecipeMenuCommandTests {
  private func commands(
    banished: Bool = false, withDuplicate: Bool = true
  ) -> RecipeCommands {
    RecipeCommands(isBanished: banished, canDuplicate: withDuplicate)
  }

  @Test func duplicateIsCommandDAndPrintIsCommandP() {
    #expect(MenuCommand.duplicateRecipe.shortcut.key == "d")
    #expect(MenuCommand.duplicateRecipe.shortcut.modifiers == .command)
    #expect(MenuCommand.printRecipe.shortcut.key == "p")
    #expect(MenuCommand.printRecipe.shortcut.modifiers == .command)
  }

  @Test func theyAreNamedFromTheCopyModule() {
    let front = FrontWindow(recipe: commands())
    #expect(front.title(of: .duplicateRecipe) == Copy.recipeView.duplicate.text)
    #expect(front.title(of: .printRecipe) == Copy.recipeView.print.text)
  }

  @Test func bothNeedAnOpenRecipeAndABanishedOneCantBeCopied() {
    var front = FrontWindow(recipe: commands())
    #expect(front.isEnabled(.duplicateRecipe) && front.isEnabled(.printRecipe))
    front.recipe = commands(banished: true)
    #expect(!front.isEnabled(.duplicateRecipe))
    #expect(front.isEnabled(.printRecipe))
    front.recipe = commands(withDuplicate: false)
    #expect(!front.isEnabled(.duplicateRecipe))
    front.recipe = nil
    #expect(!front.isEnabled(.duplicateRecipe) && !front.isEnabled(.printRecipe))
  }

  @Test func eachRunsItsOwnActionOnce() {
    let recipe = commands()
    let front = FrontWindow(recipe: recipe)
    front.perform(.duplicateRecipe)
    #expect(recipe.duplicateCount == 1)
    #expect(recipe.printCount == 0)
    front.perform(.printRecipe)
    #expect(recipe.duplicateCount == 1)
    #expect(recipe.printCount == 1)
  }

  @Test func aBanishedRecipeIsNotCopiedByTheMenu() {
    let recipe = commands(banished: true)
    FrontWindow(recipe: recipe).perform(.duplicateRecipe)
    #expect(recipe.duplicateCount == 0)
  }
}
