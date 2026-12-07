import CauldronKit
import SwiftUI

// What the Mac's menu bar can ask of the front window, kept apart from the menu itself so the
// rules can be tested: which command applies to which state, and what it does. Each screen
// publishes the commands it can answer with `focusedSceneValue`, so a command acts on the
// window in front and is disabled when the window can't do it. Nothing here is Mac-only; the
// menus that read it are in `CauldronCommands`.

/// The recipe library: add a recipe, find one, summon one to open, and distill one from a link
/// or pasted text.
@MainActor
@Observable
final class LibraryCommands {
  var conjuring = false
  var summoning = false
  private(set) var findCount = 0
  private(set) var importCount = 0

  func newRecipe() { conjuring = true }
  func find() { findCount += 1 }
  func importRecipe() { importCount += 1 }
  func summon() { summoning = true }
}

/// The recipe that is open, in the library or in a window of its own.
@MainActor
@Observable
final class RecipeCommands {
  /// A banished recipe can't be copied or added to Reminders.
  var isBanished: Bool
  /// False in a recipe's own window, which is already what it would open.
  var canOpenInWindow: Bool
  /// False where a copy can't be made.
  var canDuplicate: Bool
  /// False where the recipe can't be printed.
  var canPrint: Bool
  /// False where the recipe can't be added to Reminders.
  var canSendToReminders: Bool

  private(set) var editCount = 0
  private(set) var brewCount = 0
  private(set) var openInWindowCount = 0
  private(set) var duplicateCount = 0
  private(set) var printCount = 0
  private(set) var remindersCount = 0

  init(
    isBanished: Bool = false,
    canOpenInWindow: Bool = true,
    canDuplicate: Bool = true,
    canPrint: Bool = true,
    canSendToReminders: Bool = true
  ) {
    self.isBanished = isBanished
    self.canOpenInWindow = canOpenInWindow
    self.canDuplicate = canDuplicate
    self.canPrint = canPrint
    self.canSendToReminders = canSendToReminders
  }

  func edit() { editCount += 1 }
  func brew() { brewCount += 1 }
  func openInWindow() {
    guard canOpenInWindow else { return }
    openInWindowCount += 1
  }
  func duplicate() {
    guard !isBanished, canDuplicate else { return }
    duplicateCount += 1
  }
  func printRecipe() {
    guard canPrint else { return }
    printCount += 1
  }
  func sendToReminders() {
    guard !isBanished, canSendToReminders else { return }
    remindersCount += 1
  }
}

/// A menu item that acts on the front window. New Window isn't one: it needs no window.
enum MenuCommand: CaseIterable {
  case newRecipe
  case importRecipe
  case findRecipes
  case summonRecipe
  case editRecipe
  case brewRecipe
  case addToReminders
  case duplicateRecipe
  case printRecipe
  case openRecipeInWindow

  /// New Window, which moved from Command-N to make room for New Recipe.
  static let newWindowShortcut = KeyboardShortcut("n", modifiers: [.command, .shift])

  var shortcut: KeyboardShortcut {
    switch self {
    case .newRecipe: KeyboardShortcut("n", modifiers: .command)
    // D for Distill.
    case .importRecipe: KeyboardShortcut("d", modifiers: [.command, .shift])
    case .findRecipes: KeyboardShortcut("f", modifiers: .command)
    case .summonRecipe: KeyboardShortcut("k", modifiers: .command)
    case .editRecipe: KeyboardShortcut("e", modifiers: .command)
    case .brewRecipe: KeyboardShortcut("b", modifiers: .command)
    case .addToReminders: KeyboardShortcut("r", modifiers: [.command, .shift])
    case .duplicateRecipe: KeyboardShortcut("d", modifiers: .command)
    case .printRecipe: KeyboardShortcut("p", modifiers: .command)
    case .openRecipeInWindow: KeyboardShortcut("o", modifiers: [.command, .shift])
    }
  }
}

/// Everything the front window has published, and so what the menus can do right now.
@MainActor
struct FrontWindow {
  var library: LibraryCommands?
  var recipe: RecipeCommands?
  /// Which words the menu items use.
  var wording: Wording = .everyday

  func isEnabled(_ command: MenuCommand) -> Bool {
    switch command {
    case .newRecipe, .importRecipe, .findRecipes, .summonRecipe: library != nil
    case .editRecipe, .brewRecipe: recipe != nil
    case .addToReminders: recipe.map { !$0.isBanished && $0.canSendToReminders } ?? false
    case .duplicateRecipe: recipe.map { !$0.isBanished && $0.canDuplicate } ?? false
    case .printRecipe: recipe?.canPrint ?? false
    case .openRecipeInWindow: recipe?.canOpenInWindow ?? false
    }
  }

  func title(of command: MenuCommand) -> String {
    switch command {
    case .newRecipe: Copy.macMenu.newRecipe.text
    case .importRecipe: Copy.macMenu.importRecipe.text
    case .findRecipes: Copy.macMenu.findRecipes.text
    case .summonRecipe: Copy.recipes.summon.text(wording)
    case .editRecipe: Copy.recipeView.edit.text
    case .brewRecipe: Copy.recipes.startBrewing.text(wording)
    case .addToReminders: Copy.macMenu.addToReminders.text
    case .duplicateRecipe: Copy.recipeView.duplicate.text
    case .printRecipe: Copy.recipeView.print.text
    case .openRecipeInWindow: Copy.macMenu.openInNewWindow.text
    }
  }

  /// Runs the command, or does nothing when the window can't do it.
  func perform(_ command: MenuCommand) {
    guard isEnabled(command) else { return }
    switch command {
    case .newRecipe: library?.newRecipe()
    case .importRecipe: library?.importRecipe()
    case .findRecipes: library?.find()
    case .summonRecipe: library?.summon()
    case .editRecipe: recipe?.edit()
    case .brewRecipe: recipe?.brew()
    case .addToReminders: recipe?.sendToReminders()
    case .duplicateRecipe: recipe?.duplicate()
    case .printRecipe: recipe?.printRecipe()
    case .openRecipeInWindow: recipe?.openInWindow()
    }
  }
}
