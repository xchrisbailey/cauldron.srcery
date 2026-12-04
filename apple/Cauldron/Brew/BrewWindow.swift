#if os(macOS)
  import CauldronKit
  import SwiftData
  import SwiftUI

  /// The Mac's brew window: the recipe cooked through in a window of its own, with the arrow
  /// keys for Previous and Next and Space for the step's timer. No Live Activity; the finished
  /// timers' notifications still apply.
  struct BrewWindow: View {
    private enum SessionState {
      case loading
      case loaded(BrewSession)
      case notFound
    }

    let request: BrewRequest
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var state: SessionState = .loading
    @State private var loadedRequest: BrewRequest?

    var body: some View {
      Group {
        switch state {
        case .loading:
          Brand.Colors.bg
        case .loaded(let session):
          BrewScreen(model: session.model, recipe: session.recipe, onClose: { dismiss() })
            .navigationTitle(session.recipe.title)
        case .notFound:
          EmptyState(systemImage: "timer", message: Copy.recipeView.notFound)
        }
      }
      .frame(minWidth: 480, minHeight: 560)
      .task(id: request) {
        loadSession()
      }
    }

    private func loadSession() {
      guard loadedRequest != request else { return }
      loadedRequest = request
      if let session = BrewSession.make(
        recipeID: request.recipeID, scale: request.scale, context: context)
      {
        state = .loaded(session)
      } else {
        state = .notFound
      }
    }
  }
#endif
