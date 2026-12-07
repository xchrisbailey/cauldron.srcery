import CauldronKit
import SwiftData
import SwiftUI
import Testing

@testable import Cauldron

/// What the Mac's menu bar does and when it applies. A test can't press a key, so these drive
/// the same `FrontWindow` the menus read, with the commands each screen would publish.
@MainActor
@Suite("Mac menu commands")
struct MacCommandsTests {
  private func recipeCommands(
    banished: Bool = false, inOwnWindow: Bool = false
  ) -> RecipeCommands {
    RecipeCommands(isBanished: banished, canOpenInWindow: !inOwnWindow)
  }

  // MARK: Shortcuts and titles

  @Test func noTwoCommandsShareAShortcut() {
    var seen = Set<String>()
    let shortcuts = MenuCommand.allCases.map(\.shortcut) + [MenuCommand.newWindowShortcut]
    for shortcut in shortcuts {
      let key = "\(shortcut.key.character)-\(shortcut.modifiers.rawValue)"
      #expect(seen.insert(key).inserted, "\(key) is used twice")
    }
  }

  @Test func newRecipeTakesCommandNAndNewWindowMovesToShiftCommandN() {
    #expect(MenuCommand.newRecipe.shortcut.key == "n")
    #expect(MenuCommand.newRecipe.shortcut.modifiers == .command)
    #expect(MenuCommand.newWindowShortcut.key == "n")
    #expect(MenuCommand.newWindowShortcut.modifiers == [.command, .shift])
  }

  @Test func everyCommandHasATitleFromTheCopyModule() {
    let front = FrontWindow()
    for command in MenuCommand.allCases {
      #expect(!front.title(of: command).isEmpty, "\(command)")
    }
    #expect(front.title(of: .newRecipe) == "New Recipe")
    #expect(front.title(of: .brewRecipe) == Copy.recipes.startBrewing.text)
  }

  // MARK: When a command applies

  @Test func aWindowThatPublishedNothingHasEveryCommandDisabled() {
    let front = FrontWindow()
    for command in MenuCommand.allCases {
      #expect(!front.isEnabled(command), "\(command)")
    }
  }

  @Test func theLibraryEnablesNewRecipeImportAndFind() {
    let front = FrontWindow(library: LibraryCommands())
    #expect(
      MenuCommand.allCases.filter(front.isEnabled)
        == [.newRecipe, .importRecipe, .findRecipes, .summonRecipe])
  }

  @Test func summonRecipeIsCommandKAndTitledFromTheCopyModule() {
    #expect(MenuCommand.summonRecipe.shortcut.key == "k")
    #expect(MenuCommand.summonRecipe.shortcut.modifiers == .command)
    #expect(FrontWindow().title(of: .summonRecipe) == "Find a recipe")
    #expect(FrontWindow(wording: .magic).title(of: .summonRecipe) == "Summon a recipe")
  }

  @Test func importRecipeIsDistillOnShiftCommandD() {
    #expect(MenuCommand.importRecipe.shortcut.key == "d")
    #expect(MenuCommand.importRecipe.shortcut.modifiers == [.command, .shift])
    #expect(FrontWindow().title(of: .importRecipe) == "Import Recipe…")
  }

  @Test func theRecipeMenuNeedsAnOpenRecipe() {
    var front = FrontWindow(recipe: recipeCommands())
    let recipeItems: [MenuCommand] = [
      .editRecipe, .brewRecipe, .addToReminders, .openRecipeInWindow,
    ]
    #expect(recipeItems.allSatisfy(front.isEnabled))

    front.recipe = recipeCommands(banished: true)
    #expect(front.isEnabled(.editRecipe) && front.isEnabled(.brewRecipe))
    #expect(!front.isEnabled(.addToReminders))

    front.recipe = recipeCommands(inOwnWindow: true)
    #expect(!front.isEnabled(.openRecipeInWindow), "its own window is already open")
    #expect(front.isEnabled(.editRecipe))
    #expect(front.isEnabled(.addToReminders))

    front.recipe = nil
    #expect(!recipeItems.contains(where: front.isEnabled))
  }

  // MARK: What a command does

  @Test func eachCommandRunsItsOwnActionOnce() {
    let library = LibraryCommands()
    let recipe = RecipeCommands()
    let front = FrontWindow(library: library, recipe: recipe)
    for command in [
      MenuCommand.newRecipe, .importRecipe, .findRecipes, .summonRecipe, .editRecipe,
      .brewRecipe, .addToReminders, .openRecipeInWindow,
    ] {
      front.perform(command)
    }
    #expect(library.conjuring)
    #expect(library.summoning)
    #expect(library.importCount == 1)
    #expect(library.findCount == 1)
    #expect(recipe.editCount == 1)
    #expect(recipe.brewCount == 1)
    #expect(recipe.remindersCount == 1)
    #expect(recipe.openInWindowCount == 1)
  }

  @Test func aCommandTheWindowCantAnswerDoesNothing() {
    let recipe = RecipeCommands(
      isBanished: true, canDuplicate: false, canPrint: false, canSendToReminders: false)
    let front = FrontWindow(recipe: recipe)
    front.perform(.newRecipe)
    front.perform(.findRecipes)
    // A banished recipe can't be copied or added to Reminders, and this one has no way to be.
    front.perform(.addToReminders)
    front.perform(.duplicateRecipe)
    front.perform(.printRecipe)
    #expect(recipe.editCount == 0)
    #expect(recipe.brewCount == 0)
    #expect(recipe.remindersCount == 0)
    #expect(recipe.duplicateCount == 0)
    #expect(recipe.printCount == 0)
    #expect(recipe.openInWindowCount == 0)
  }
}
