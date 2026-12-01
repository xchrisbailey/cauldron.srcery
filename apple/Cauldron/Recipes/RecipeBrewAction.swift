import Bedrock
import CauldronKit
import SwiftData
import SwiftUI

/// "Start cooking" on a recipe's page: opens Cook mode at the scale the cook chose. On iPhone
/// and iPad it covers the screen, from the shell's `BrewLauncher` where there is one; on the Mac
/// it opens a window of its own.
struct RecipeBrewAction: View {
  @Environment(\.wording) private var wording
  let recipe: RecipeRecord
  let scale: Scale
  /// Whether the label stretches across its row, as the floating button on iPhone does.
  var fullWidth = false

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
      Label {
        Text(verbatim: Copy.recipes.startBrewing.text(wording))
      } icon: {
        Image(systemName: "flame")
      }
      .frame(maxWidth: fullWidth ? .infinity : nil)
    }
    .disabled(recipe.isBanished)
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
