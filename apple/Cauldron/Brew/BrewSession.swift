import CauldronKit
import Foundation
import SwiftData

/// One brew in progress: its model, and the recipe it will mark cooked.
struct BrewSession: Identifiable {
  let id = UUID()
  let model: BrewModel
  let recipe: RecipeRecord

  /// Starts brewing a recipe at a scale, in the unit system the cook chose on the recipe's page.
  @MainActor
  static func make(recipe: RecipeRecord, scale: Scale, context: ModelContext) -> BrewSession {
    let plan = BrewPlan(
      BrewRecipe(recipe), scale: scale, units: UnitPreference.current(in: context))
    return BrewSession(model: BrewLive.model(for: plan), recipe: recipe)
  }

  /// The same, looking the recipe up; nil when it has been banished or doesn't exist.
  @MainActor
  static func make(recipeID: UUID, scale: Scale, context: ModelContext) -> BrewSession? {
    var lookup = FetchDescriptor<RecipeRecord>(predicate: #Predicate { $0.id == recipeID })
    lookup.fetchLimit = 1
    guard let recipe = (try? context.fetch(lookup))?.first, !recipe.isBanished else { return nil }
    return make(recipe: recipe, scale: scale, context: context)
  }
}

#if os(iOS)
  import Observation

  /// Where brew mode opens from on iPhone and iPad. The shell owns it and covers the whole app
  /// with the brew it holds, so the brew survives the recipe's page being rebuilt, as it is when
  /// a foldable iPhone opens or closes and the library and the recipe move side by side.
  @MainActor
  @Observable
  final class BrewLauncher {
    var session: BrewSession?
  }
#endif
