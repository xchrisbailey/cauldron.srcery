/// Estimating a recipe's macros from its ingredients (decision 40). The half for saved recipes,
/// which goes through the app's `AIJobQueue`, extends this in the app; an import's or a draft's
/// estimate extends it here, where the share sheet can reach it. Neither ever fills an estimate
/// from the on-device model: `RecipeAIService.estimator` is the cloud provider alone.
@MainActor
public enum RecipeMacroEstimates {}
