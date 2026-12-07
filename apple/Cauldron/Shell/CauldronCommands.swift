#if os(macOS)
  import CauldronKit
  import SwiftUI

  /// The ids of the windows the app opens by name.
  enum WindowID {
    static let main = "main"
    static let recipe = "recipe"
  }

  /// The Mac's menu bar: New Recipe and Import in File, Find and Summon in Edit, and a Recipe
  /// menu for the open recipe. Each item acts on the front window and is disabled when that
  /// window can't do it. What each one does and when it applies is `FrontWindow`; this only lays
  /// the menus out.
  struct CauldronCommands: Commands {
    @FocusedValue(LibraryCommands.self) private var library
    @FocusedValue(RecipeCommands.self) private var recipe
    @Environment(\.openWindow) private var openWindow
    @AppStorage(MagicWords.storageKey) private var magicWords = false

    private var front: FrontWindow {
      FrontWindow(library: library, recipe: recipe, wording: MagicWords.wording(magicWords))
    }

    var body: some Commands {
      // New Recipe takes Command-N; New Window moves to Shift-Command-N.
      CommandGroup(replacing: .newItem) {
        item(.newRecipe)
        item(.importRecipe)
        Button(Copy.macMenu.newWindow.text) { openWindow(id: WindowID.main) }
          .keyboardShortcut(MenuCommand.newWindowShortcut)
      }
      CommandGroup(after: .textEditing) {
        item(.findRecipes)
        item(.summonRecipe)
      }
      CommandMenu(Copy.pageTitles.recipe.text) {
        item(.editRecipe)
        item(.brewRecipe)
        Divider()
        item(.addToReminders)
        item(.duplicateRecipe)
        item(.printRecipe)
        Divider()
        item(.openRecipeInWindow)
      }
      // Print lives in the Recipe menu, where it acts on the open recipe.
      CommandGroup(replacing: .printItem) {}
    }

    private func item(_ command: MenuCommand) -> some View {
      let front = front
      return Button(front.title(of: command)) { front.perform(command) }
        .keyboardShortcut(command.shortcut)
        .disabled(!front.isEnabled(command))
    }
  }
#endif
