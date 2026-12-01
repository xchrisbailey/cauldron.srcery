import CauldronKit
import SwiftUI

// What the Mac's menu bar can ask of the front window, kept apart from the menu itself so the
// rules can be tested: which command applies to which state, and what it does. Each screen
// publishes the commands it can answer with `focusedSceneValue`, so a command acts on the
// window in front and is disabled when the window can't do it. Nothing here is Mac-only; the
// menus that read it are in `CauldronCommands`.

/// The recipe library: add a recipe, find one, summon one to open, and distill one from a link
/// or pasted text.
struct LibraryCommands {
  let newRecipe: () -> Void
  let find: () -> Void
  let importRecipe: () -> Void
  let summon: () -> Void
}

/// The recipe that is open, in the library or in a window of its own.
struct RecipeCommands {
  /// A banished recipe can't be copied.
  let isBanished: Bool
  let edit: () -> Void
  let brew: () -> Void
  /// Nil in a recipe's own window, which is already what it would open.
  let openInWindow: (() -> Void)?
  /// Nil where a copy can't be made.
  var duplicate: (() -> Void)?
  /// Nil where the recipe can't be printed.
  var printRecipe: (() -> Void)?
}

extension FocusedValues {
  @Entry var libraryCommands: LibraryCommands?
  @Entry var recipeCommands: RecipeCommands?
}

/// A menu item that acts on the front window. New Window isn't one: it needs no window.
enum MenuCommand: CaseIterable {
  case newRecipe
  case importRecipe
  case findRecipes
  case summonRecipe
  case editRecipe
  case brewRecipe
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
    case .duplicateRecipe: KeyboardShortcut("d", modifiers: .command)
    case .printRecipe: KeyboardShortcut("p", modifiers: .command)
    case .openRecipeInWindow: KeyboardShortcut("o", modifiers: [.command, .shift])
    }
  }
}

/// Everything the front window has published, and so what the menus can do right now.
struct FrontWindow {
  var library: LibraryCommands?
  var recipe: RecipeCommands?
  /// Which words the menu items use.
  var wording: Wording = .everyday

  func isEnabled(_ command: MenuCommand) -> Bool {
    switch command {
    case .newRecipe, .importRecipe, .findRecipes, .summonRecipe: library != nil
    case .editRecipe, .brewRecipe: recipe != nil
    case .duplicateRecipe: recipe.map { !$0.isBanished && $0.duplicate != nil } ?? false
    case .printRecipe: recipe?.printRecipe != nil
    case .openRecipeInWindow: recipe?.openInWindow != nil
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
    case .duplicateRecipe: Copy.recipeView.duplicate.text
    case .printRecipe: Copy.recipeView.print.text
    case .openRecipeInWindow: Copy.macMenu.openInNewWindow.text
    }
  }

  /// Runs the command, or does nothing when the window can't do it.
  @MainActor
  func perform(_ command: MenuCommand) {
    guard isEnabled(command) else { return }
    switch command {
    case .newRecipe: library?.newRecipe()
    case .importRecipe: library?.importRecipe()
    case .findRecipes: library?.find()
    case .summonRecipe: library?.summon()
    case .editRecipe: recipe?.edit()
    case .brewRecipe: recipe?.brew()
    case .duplicateRecipe: recipe?.duplicate?()
    case .printRecipe: recipe?.printRecipe?()
    case .openRecipeInWindow: recipe?.openInWindow?()
    }
  }
}
