import CauldronKit
import SwiftData
import SwiftUI
import Testing

@testable import Cauldron

/// The Recipe menu's Duplicate, Print, and Add to Reminders.
@MainActor
@Suite("Recipe menu: duplicate, print, and Reminders")
struct RecipeMenuCommandTests {
  private func commands(
    banished: Bool = false, withDuplicate: Bool = true, withReminders: Bool = true
  ) -> RecipeCommands {
    RecipeCommands(
      isBanished: banished, canDuplicate: withDuplicate, canSendToReminders: withReminders)
  }

  private func ingredient(_ item: String) -> Ingredient {
    Ingredient(
      section: nil,
      quantity: Quantity(min: 1, max: nil),
      unit: .cup,
      item: item,
      note: nil,
      optional: false,
      alt: nil,
      original: "1 cup \(item)",
      itemKey: ingredientKey(item)
    )
  }

  @Test func duplicateIsCommandDPrintIsCommandPAndAddToRemindersIsShiftCommandR() {
    #expect(MenuCommand.duplicateRecipe.shortcut.key == "d")
    #expect(MenuCommand.duplicateRecipe.shortcut.modifiers == .command)
    #expect(MenuCommand.printRecipe.shortcut.key == "p")
    #expect(MenuCommand.printRecipe.shortcut.modifiers == .command)
    #expect(MenuCommand.addToReminders.shortcut.key == "r")
    #expect(MenuCommand.addToReminders.shortcut.modifiers == [.command, .shift])
  }

  @Test func theyAreNamedFromTheCopyModule() {
    #expect(Copy.macMenu.addToReminders == .plain("Add to Reminders…"))
    let front = FrontWindow(recipe: commands())
    #expect(front.title(of: .duplicateRecipe) == Copy.recipeView.duplicate.text)
    #expect(front.title(of: .printRecipe) == Copy.recipeView.print.text)
    #expect(front.title(of: .addToReminders) == Copy.macMenu.addToReminders.text)
    #expect(front.title(of: .addToReminders) == "Add to Reminders…")
    #expect(FrontWindow(wording: .magic).title(of: .addToReminders) == "Add to Reminders…")
  }

  @Test func theyNeedAnOpenRecipeAndRespectBanishedAndAvailabilityFlags() {
    var front = FrontWindow(recipe: commands())
    #expect(
      front.isEnabled(.duplicateRecipe) && front.isEnabled(.printRecipe)
        && front.isEnabled(.addToReminders))

    front.recipe = commands(banished: true)
    #expect(!front.isEnabled(.duplicateRecipe))
    #expect(!front.isEnabled(.addToReminders))
    #expect(front.isEnabled(.printRecipe))

    front.recipe = commands(withDuplicate: false, withReminders: false)
    #expect(!front.isEnabled(.duplicateRecipe))
    #expect(!front.isEnabled(.addToReminders))
    #expect(front.isEnabled(.printRecipe))

    front.recipe = nil
    #expect(
      !front.isEnabled(.duplicateRecipe) && !front.isEnabled(.printRecipe)
        && !front.isEnabled(.addToReminders))
  }

  @Test func eachRunsItsOwnActionOnce() {
    let recipe = commands()
    let front = FrontWindow(recipe: recipe)
    front.perform(.duplicateRecipe)
    #expect(recipe.duplicateCount == 1)
    #expect(recipe.printCount == 0)
    #expect(recipe.remindersCount == 0)
    front.perform(.printRecipe)
    #expect(recipe.duplicateCount == 1)
    #expect(recipe.printCount == 1)
    #expect(recipe.remindersCount == 0)
    front.perform(.addToReminders)
    #expect(recipe.duplicateCount == 1)
    #expect(recipe.printCount == 1)
    #expect(recipe.remindersCount == 1)
    #expect(recipe.editCount == 0)
    #expect(recipe.brewCount == 0)
    #expect(recipe.openInWindowCount == 0)
  }

  @Test func aBanishedOrDisabledRecipeIsNotSentToRemindersByTheMenuOrCommand() {
    let banished = commands(banished: true)
    FrontWindow(recipe: banished).perform(.duplicateRecipe)
    FrontWindow(recipe: banished).perform(.addToReminders)
    banished.sendToReminders()
    #expect(banished.duplicateCount == 0)
    #expect(banished.remindersCount == 0)

    let noIngredients = commands(withReminders: false)
    FrontWindow(recipe: noIngredients).perform(.addToReminders)
    noIngredients.sendToReminders()
    #expect(noIngredients.remindersCount == 0)
  }

  #if os(macOS)
    @Test func detailCommandsStaySyncedWhenIngredientsOrBanishStateChange() throws {
      let container = try CauldronStore.container(.inMemory)
      let context = ModelContext(container)
      let recipe = RecipeRecord(title: "Soup")
      context.insert(recipe)

      // Starts with 0 ingredients: disabled in both main window and standalone RecipeWindow.
      let mainCommands = RecipeDetailView.makeCommands(for: recipe, inOwnWindow: false)
      #expect(!mainCommands.canSendToReminders)
      #expect(mainCommands.canOpenInWindow)
      #expect(!FrontWindow(recipe: mainCommands).isEnabled(.addToReminders))

      let ownWindowCommands = RecipeDetailView.makeCommands(for: recipe, inOwnWindow: true)
      #expect(!ownWindowCommands.canSendToReminders)
      #expect(!ownWindowCommands.canOpenInWindow)
      #expect(!FrontWindow(recipe: ownWindowCommands).isEnabled(.addToReminders))

      // Editing 0 -> N ingredients immediately enables Add to Reminders.
      recipe.ingredients = [ingredient("broth")]
      RecipeDetailView.syncCommands(mainCommands, for: recipe)
      RecipeDetailView.syncCommands(ownWindowCommands, for: recipe)
      #expect(mainCommands.canSendToReminders)
      #expect(FrontWindow(recipe: mainCommands).isEnabled(.addToReminders))
      #expect(FrontWindow(recipe: ownWindowCommands).isEnabled(.addToReminders))

      // Banishing disables it; restoring re-enables it while ingredients remain.
      RecipeLibrary.banish(recipe)
      RecipeDetailView.syncCommands(mainCommands, for: recipe)
      #expect(mainCommands.isBanished)
      #expect(!FrontWindow(recipe: mainCommands).isEnabled(.addToReminders))

      RecipeLibrary.restore(recipe)
      RecipeDetailView.syncCommands(mainCommands, for: recipe)
      #expect(!mainCommands.isBanished)
      #expect(FrontWindow(recipe: mainCommands).isEnabled(.addToReminders))

      // Editing N -> 0 or blank-only ingredients immediately disables Add to Reminders again.
      recipe.ingredients = [
        Ingredient(
          section: nil,
          quantity: nil,
          unit: nil,
          item: "   ",
          note: nil,
          optional: false,
          alt: nil,
          original: "\n\t ",
          itemKey: ""
        )
      ]
      RecipeDetailView.syncCommands(mainCommands, for: recipe)
      RecipeDetailView.syncCommands(ownWindowCommands, for: recipe)
      #expect(!mainCommands.canSendToReminders)
      #expect(!FrontWindow(recipe: mainCommands).isEnabled(.addToReminders))
      #expect(!FrontWindow(recipe: ownWindowCommands).isEnabled(.addToReminders))

      recipe.ingredients = []
      RecipeDetailView.syncCommands(mainCommands, for: recipe)
      RecipeDetailView.syncCommands(ownWindowCommands, for: recipe)
      #expect(!mainCommands.canSendToReminders)
      #expect(!FrontWindow(recipe: mainCommands).isEnabled(.addToReminders))
      #expect(!FrontWindow(recipe: ownWindowCommands).isEnabled(.addToReminders))
    }

    @Test func focusedCommandsAreClearedWhileAnyModalSheetIsPresented() throws {
      let container = try CauldronStore.container(.inMemory)
      let context = ModelContext(container)
      let recipe = RecipeRecord(title: "Soup")
      recipe.ingredients = [ingredient("broth")]
      context.insert(recipe)

      let commands = RecipeDetailView.makeCommands(for: recipe, inOwnWindow: false)
      let state = RecipeDetailState(servings: 4)
      #expect(RecipeDetailView.focusedCommands(commands, state: state) === commands)
      #expect(
        FrontWindow(recipe: RecipeDetailView.focusedCommands(commands, state: state)).isEnabled(
          .addToReminders))

      state.editing = true
      #expect(RecipeDetailView.focusedCommands(commands, state: state) == nil)
      #expect(
        !FrontWindow(recipe: RecipeDetailView.focusedCommands(commands, state: state)).isEnabled(
          .addToReminders))
      state.editing = false

      RecipeDetailView.openReminders(for: recipe, state: state)
      #expect(state.reminders != nil)
      #expect(RecipeDetailView.focusedCommands(commands, state: state) == nil)
      #expect(
        !FrontWindow(recipe: RecipeDetailView.focusedCommands(commands, state: state)).isEnabled(
          .duplicateRecipe))
      state.reminders = nil

      let copy = RecipeRecord(title: "Soup Copy")
      context.insert(copy)
      state.copy = copy
      #expect(RecipeDetailView.focusedCommands(commands, state: state) == nil)
      #expect(
        !FrontWindow(recipe: RecipeDetailView.focusedCommands(commands, state: state)).isEnabled(
          .printRecipe))
      state.copy = nil

      #expect(RecipeDetailView.focusedCommands(commands, state: state) === commands)
    }
  #endif

  @Test func openingRemindersFromDetailRespectsEmptyBanishedAndModalSheetGuards() throws {
    let container = try CauldronStore.container(.inMemory)
    let context = ModelContext(container)
    let recipe = RecipeRecord(title: "Soup")
    context.insert(recipe)

    let state = RecipeDetailState(servings: 4)
    RecipeDetailView.openReminders(for: recipe, state: state)
    #expect(state.reminders == nil)

    recipe.ingredients = [
      Ingredient(
        section: nil,
        quantity: nil,
        unit: nil,
        item: "  ",
        note: nil,
        optional: false,
        alt: nil,
        original: "\t ",
        itemKey: ""
      )
    ]
    RecipeDetailView.openReminders(for: recipe, state: state)
    #expect(state.reminders == nil)

    recipe.ingredients = [ingredient("broth")]
    RecipeLibrary.banish(recipe)
    RecipeDetailView.openReminders(for: recipe, state: state)
    #expect(state.reminders == nil)

    RecipeLibrary.restore(recipe)

    // Refuses to open Reminders while RecipeEditorSheet or RecipeCopySheet is open.
    state.editing = true
    RecipeDetailView.openReminders(for: recipe, state: state)
    #expect(state.reminders == nil)
    state.editing = false

    let copy = RecipeRecord(title: "Soup Copy")
    context.insert(copy)
    state.copy = copy
    RecipeDetailView.openReminders(for: recipe, state: state)
    #expect(state.reminders == nil)
    state.copy = nil

    // Opens once when clear, and ignores repeat triggers while already open.
    RecipeDetailView.openReminders(for: recipe, state: state, units: .us)
    let presentation = try #require(state.reminders)
    #expect(presentation.model.unitChoice == .us)

    RecipeDetailView.openReminders(for: recipe, state: state, units: .metric)
    #expect(state.reminders?.id == presentation.id)
    #expect(state.reminders?.model === presentation.model)
    #expect(state.reminders?.model.unitChoice == .us)
  }
}
