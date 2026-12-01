import CauldronKit
import SwiftData
import SwiftUI

/// "Start brewing" on a recipe's page: opens brew mode at the scale the cook chose. On iPhone
/// and iPad it covers the screen, from the shell's `BrewLauncher` where there is one; on the Mac
/// it opens a window of its own.
struct RecipeBrewAction: View {
  @Environment(\.wording) private var wording
  let recipe: RecipeRecord
  let scale: Scale

  @Environment(\.modelContext) private var context
  #if os(iOS)
    @Environment(BrewLauncher.self) private var launcher: BrewLauncher?
    /// The brew covered from here when there is no shell above, as in a preview.
    @State private var session: BrewSession?
  #else
    @Environment(\.openWindow) private var openWindow
  #endif

  var body: some View {
    Button(action: start) {
      Text(verbatim: Copy.recipes.startBrewing.text(wording))
    }
    .buttonStyle(RecipeActionButtonStyle(.primary))
    #if os(iOS)
      .fullScreenCover(item: $session) { session in
        BrewScreen(model: session.model, recipe: session.recipe, onClose: { self.session = nil })
      }
    #endif
  }

  private func start() {
    #if os(iOS)
      let started = BrewSession.make(recipe: recipe, scale: scale, context: context)
      if let launcher { launcher.session = started } else { session = started }
    #else
      openWindow(value: BrewRequest(recipeID: recipe.id, scale: scale))
    #endif
  }
}
