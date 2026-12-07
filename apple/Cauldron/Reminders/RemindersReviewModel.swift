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
  private var errorProtectedListID: String?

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

  func phase(in reminders: RemindersService) -> RemindersReviewPhase {
    switch reminders.authorization {
    case .notDetermined:
      return .setup
    case .denied:
      return .denied
    case .restricted:
      return .restricted
    case .authorized:
      if reminders.writableLists.isEmpty {
        return .noLists
      }
      if activeList(in: reminders) != nil {
        return .checklist
      }
      if oneOffListID != nil {
        return .pickOneOff(missingTitle: lastOneOffListTitle)
      }
      if case .missing(let fallbackTitle) = reminders.resolution {
        return .pickDefault(missingTitle: fallbackTitle)
      }
      return .pickDefault(missingTitle: nil)
    }
  }

  func selectOneOffList(_ listID: String, title: String? = nil) {
    oneOffListID = listID
    if let title {
      lastOneOffListTitle = title
    }
    saveErrorListTitle = nil
    errorProtectedListID = nil
  }

  /// Applies a list selection from the inline setup or missing-list recovery picker while keeping
  /// one-off overrides isolated from this device's saved Settings default.
  func selectRecoveryList(_ list: RemindersListSummary, in reminders: RemindersService) {
    if oneOffListID != nil {
      selectOneOffList(list.id, title: list.title)
    } else {
      reminders.selectDefault(listID: list.id)
      saveErrorListTitle = nil
      errorProtectedListID = nil
    }
  }

  func recordOneOffTitleIfNeeded(in reminders: RemindersService) {
    guard let oneOffListID,
      let current = reminders.writableLists.first(where: { $0.id == oneOffListID })
    else { return }
    lastOneOffListTitle = current.title
  }

  func handlePhaseTransition(
    from oldPhase: RemindersReviewPhase,
    to newPhase: RemindersReviewPhase,
    in reminders: RemindersService
  ) {
    if oldPhase != newPhase {
      saveErrorListTitle = nil
      errorProtectedListID = nil
    }
    recordOneOffTitleIfNeeded(in: reminders)
  }

  func handleActiveListTransition(
    from oldID: String?,
    to newID: String?,
    in reminders: RemindersService
  ) {
    if oldID != newID {
      if let protectedID = errorProtectedListID, newID == protectedID {
        errorProtectedListID = nil
      } else {
        saveErrorListTitle = nil
        errorProtectedListID = nil
      }
    }
    recordOneOffTitleIfNeeded(in: reminders)
  }

  func toggleAll() {
    selection.toggleAll()
  }

  @discardableResult
  func submit(using reminders: RemindersService) async -> (count: Int, listTitle: String)? {
    guard !isSubmitting else { return nil }
    guard let target = activeList(in: reminders) else { return nil }
    if oneOffListID == target.id {
      lastOneOffListTitle = target.title
    }
    let drafts = selection.drafts(for: unitChoice)
    guard !drafts.isEmpty else { return nil }

    isSubmitting = true
    saveErrorListTitle = nil
    errorProtectedListID = nil

    let payloads = drafts.map { ReminderPayload(title: $0.title, notes: $0.notes) }
    do {
      try await reminders.addReminders(payloads, toListID: target.id)
      isSubmitting = false
      return (count: payloads.count, listTitle: target.title)
    } catch {
      await reminders.refresh()
      isSubmitting = false
      if let resolved = activeList(in: reminders) {
        saveErrorListTitle = target.title
        errorProtectedListID = resolved.id
      } else {
        saveErrorListTitle = nil
        errorProtectedListID = nil
      }
      return nil
    }
  }
}
