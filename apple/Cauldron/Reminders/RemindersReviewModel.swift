import CauldronKit
import Foundation
import Observation

/// Snapshot-backed UI model for reviewing and sending recipe ingredients to Apple Reminders.
@MainActor
@Observable
final class RemindersReviewModel {
  let scale: Scale
  var selection: RemindersReviewSelection
  var unitChoice: UnitSystemChoice {
    didSet {
      selection.system = unitChoice
    }
  }
  var oneOffListID: String?
  private(set) var lastOneOffListTitle: String?
  private(set) var isSubmitting = false
  var saveErrorListTitle: String?

  init(
    ingredients: [Ingredient],
    recipeTitle: String,
    servings: Int?,
    scale: Scale,
    unitChoice: UnitSystemChoice,
    canRewriteIngredients: Bool
  ) {
    self.scale = scale
    self.unitChoice = unitChoice
    self.selection = RemindersReviewSelection(
      ingredients: ingredients,
      recipeTitle: recipeTitle,
      factor: scale.factor(recipeServings: servings),
      system: unitChoice,
      canRewriteIngredients: canRewriteIngredients
    )
  }

  convenience init(recipe: RecipeRecord, scale: Scale, unitChoice: UnitSystemChoice) {
    self.init(
      ingredients: recipe.ingredients,
      recipeTitle: recipe.title,
      servings: recipe.servings,
      scale: scale,
      unitChoice: unitChoice,
      canRewriteIngredients: recipe.canRewriteIngredients
    )
  }

  subscript(selected rowID: Int) -> Bool {
    get { selection.isSelected(rowID: rowID) }
    set { selection.setSelected(newValue, rowID: rowID) }
  }

  func activeList(in reminders: RemindersService) -> RemindersListSummary? {
    guard reminders.authorization == .authorized else { return nil }
    if let oneOffListID {
      return reminders.writableLists.first { $0.id == oneOffListID }
    }
    return reminders.resolvedList
  }

  func selectOneOffList(_ listID: String, title: String? = nil) {
    oneOffListID = listID
    if let title {
      lastOneOffListTitle = title
    }
    saveErrorListTitle = nil
  }

  func toggleAll() {
    selection.toggleAll()
  }

  @discardableResult
  func submit(using reminders: RemindersService) async -> (count: Int, listTitle: String)? {
    guard !isSubmitting else { return nil }
    guard let target = activeList(in: reminders) else { return nil }
    let drafts = selection.drafts(for: unitChoice)
    guard !drafts.isEmpty else { return nil }

    isSubmitting = true
    saveErrorListTitle = nil

    let payloads = drafts.map { ReminderPayload(title: $0.title, notes: $0.notes) }
    do {
      try await reminders.addReminders(payloads, toListID: target.id)
      isSubmitting = false
      return (count: payloads.count, listTitle: target.title)
    } catch {
      isSubmitting = false
      saveErrorListTitle = target.title
      return nil
    }
  }
}
