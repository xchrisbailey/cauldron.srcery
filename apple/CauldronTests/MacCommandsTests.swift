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
  /// Counts how often a command's closure ran.
  private final class Calls {
    var count = 0
    func tick() { count += 1 }
  }

  private func recipeCommands(
    banished: Bool = false, inOwnWindow: Bool = false, calls: Calls = Calls()
  ) -> RecipeCommands {
    RecipeCommands(
      isBanished: banished, edit: calls.tick, brew: calls.tick,
      openInWindow: inOwnWindow ? nil : calls.tick)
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
    let front = FrontWindow(
      library: LibraryCommands(newRecipe: {}, find: {}, importRecipe: {}, summon: {}))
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
    let recipeItems: [MenuCommand] = [.editRecipe, .brewRecipe, .openRecipeInWindow]
    #expect(recipeItems.allSatisfy(front.isEnabled))

    front.recipe = recipeCommands(banished: true)
    #expect(front.isEnabled(.editRecipe) && front.isEnabled(.brewRecipe))

    front.recipe = recipeCommands(inOwnWindow: true)
    #expect(!front.isEnabled(.openRecipeInWindow), "its own window is already open")
    #expect(front.isEnabled(.editRecipe))

    front.recipe = nil
    #expect(!recipeItems.contains(where: front.isEnabled))
  }

  // MARK: What a command does

  @Test func eachCommandRunsItsOwnClosureOnce() {
    let new = Calls()
    let importing = Calls()
    let find = Calls()
    let summon = Calls()
    let edit = Calls()
    let brew = Calls()
    let window = Calls()
    let front = FrontWindow(
      library: LibraryCommands(
        newRecipe: new.tick, find: find.tick, importRecipe: importing.tick,
        summon: summon.tick),
      recipe: RecipeCommands(
        isBanished: false, edit: edit.tick, brew: brew.tick, openInWindow: window.tick))
    for command in [
      MenuCommand.newRecipe, .importRecipe, .findRecipes, .summonRecipe, .editRecipe,
      .brewRecipe, .openRecipeInWindow,
    ] {
      front.perform(command)
    }
    #expect(
      [new, importing, find, summon, edit, brew, window].map(\.count)
        == [1, 1, 1, 1, 1, 1, 1])
  }

  @Test func aCommandTheWindowCantAnswerDoesNothing() {
    let calls = Calls()
    let front = FrontWindow(recipe: recipeCommands(banished: true, calls: calls))
    front.perform(.newRecipe)
    front.perform(.findRecipes)
    // A banished recipe can't be copied, and this one has no way to be.
    front.perform(.duplicateRecipe)
    front.perform(.printRecipe)
    #expect(calls.count == 0)
  }
}
