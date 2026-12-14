import CauldronKit
import SwiftUI

/// The one control that hands a recipe's per-serving macros to Macro Major. The recipe page's
/// overflow menu and its macros card both use it, so they read the same and send the same link.
///
/// Macro Major confirms the servings, Meal and Day with the cook, so nothing is logged until they
/// say so there.
struct LogInMacroMajorButton: View {
  let recipe: RecipeRecord
  @Environment(\.macroMajor) private var macroMajor: MacroMajorLauncher

  var body: some View {
    Button {
      macroMajor.log(recipe)
    } label: {
      Label {
        Text(verbatim: Copy.recipeView.logInMacroMajor.text)
      } icon: {
        Image(systemName: "arrow.up.forward.app")
      }
    }
    .disabled(macroMajor.isLoggingDisabled(recipe))
  }
}
