import Foundation
import SwiftData

// Retired models (#282). Cauldron used to plan the week, build a Gather list and track what
// was eaten; those moved out of the app (#285). The production CloudKit schema can't drop a
// record type or a field, and dropping a model from the local schema would migrate the store,
// so every model here stays registered in `CauldronStore.models`, field for field, with the
// same defaults it shipped with.
//
// Nothing may read or write these. They exist only so the store keeps opening and syncing
// exactly as before, and so the data stays in iCloud for a later app to export. Don't add to
// them, rename them or give them behaviour.

/// Was an entry on the week plan.
@Model
final class PlanEntryRecord {
  var id: UUID = UUID()
  var dayKey: String = ""
  var slotRaw: String = "dinner"
  var title: String = ""
  var servings: Int?
  var position: Int = 0
  var createdAt: Date = Date.now
  var updatedAt: Date = Date.now
  var recipe: RecipeRecord?
  var batch: PlannedBatchRecord?

  init() {}
}

/// Was a planned quantity of a recipe in one week.
@Model
final class PlannedBatchRecord {
  var id: UUID = UUID()
  var weekStartKey: String = ""
  var title: String = ""
  var totalServings: Int = 1
  var ingredientYield: Int = 1
  var createdAt: Date = Date.now
  var updatedAt: Date = Date.now
  var recipe: RecipeRecord?
  @Relationship(deleteRule: .cascade, inverse: \PlanEntryRecord.batch)
  var entries: [PlanEntryRecord]? = []

  init() {}
}

/// Was a line on a week's Gather list.
@Model
final class GatherItemRecord {
  var id: UUID = UUID()
  var weekStartKey: String = ""
  var item: String = ""
  var itemKey: String = ""
  var quantityMin: Double?
  var quantityMax: Double?
  var unitRaw: String?
  var aisleRaw: String?
  var checked: Bool = false
  var manual: Bool = false
  var position: Int = 0
  var createdAt: Date = Date.now
  var updatedAt: Date = Date.now

  @Relationship(deleteRule: .cascade, inverse: \GatherSourceRecord.item)
  var sources: [GatherSourceRecord]? = []

  init() {}
}

/// Was how much of a Gather line one recipe asked for.
@Model
final class GatherSourceRecord {
  var id: UUID = UUID()
  var quantityMin: Double?
  var quantityMax: Double?
  var unitRaw: String?
  var item: GatherItemRecord?
  var recipe: RecipeRecord?

  init() {}
}

/// Was something already in the pantry.
@Model
final class PantryItemRecord {
  var id: UUID = UUID()
  var itemKey: String = ""
  var createdAt: Date = Date.now

  init() {}
}

/// Was something eaten, on the diary.
@Model
final class DiaryEntryRecord {
  var id: UUID = UUID()
  var dayKey: String = ""
  var slotRaw: String = "snack"
  var name: String = ""
  var amount: String?
  var servings: Double = 1
  var calories: Double?
  var protein: Double?
  var carbs: Double?
  var fat: Double?
  var sourceRaw: String = "manual"
  var position: Int = 0
  var macrosPending: Bool = false
  var createdAt: Date = Date.now
  var updatedAt: Date = Date.now
  var recipe: RecipeRecord?

  @Relationship(deleteRule: .cascade, inverse: \AIJobRecord.diaryEntry)
  var aiJobs: [AIJobRecord]? = []

  init() {}
}

/// Was a food kept for one-tap logging.
@Model
final class FavouriteRecord {
  var id: UUID = UUID()
  var key: String = ""
  var name: String = ""
  var amount: String?
  var servings: Double = 1
  var calories: Double?
  var protein: Double?
  var carbs: Double?
  var fat: Double?
  var sourceRaw: String = "manual"
  var createdAt: Date = Date.now
  var updatedAt: Date = Date.now
  var recipe: RecipeRecord?

  init() {}
}

/// Was a weigh-in.
@Model
final class WeighInRecord {
  var id: UUID = UUID()
  var dayKey: String = ""
  var weightKg: Double = 0
  var healthSampleID: String?
  var createdAt: Date = Date.now
  var updatedAt: Date = Date.now

  init() {}
}

/// Was a Health weight reading removed from Cauldron.
@Model
final class HealthDismissalRecord {
  var id: UUID = UUID()
  var sampleID: String = ""
  var createdAt: Date = Date.now

  init() {}
}

/// Was the macro calculator's inputs.
@Model
final class BodyProfileRecord {
  var id: UUID = UUID()
  var sexRaw: String = "unspecified"
  var birthDateKey: String?
  var heightCm: Double?
  var activityRaw: String = "light"
  var goalRaw: String = "maintain"
  var weeklyRateKg: Double = 0
  var proteinPerKg: Double = 1.8
  var fatShare: Double = 0.25
  var weightUnitRaw: String = "kg"
  var heightUnitRaw: String = "cm"
  var createdAt: Date = Date.now
  var updatedAt: Date = Date.now

  init() {}
}

/// Was the daily macro targets.
@Model
final class TargetsRecord {
  var id: UUID = UUID()
  var calories: Int = 0
  var protein: Int = 0
  var carbs: Int = 0
  var fat: Int = 0
  var caloriesOverridden: Bool = false
  var proteinOverridden: Bool = false
  var carbsOverridden: Bool = false
  var fatOverridden: Bool = false
  var checkedInOnKey: String?
  var createdAt: Date = Date.now
  var updatedAt: Date = Date.now

  init() {}
}

/// Was a macro estimate waiting for the cloud model.
@Model
final class AIJobRecord {
  var id: UUID = UUID()
  var kindRaw: String = "recipeMacros"
  var statusRaw: String = "waiting"
  var input: String?
  var attempts: Int = 0
  var lastError: String?
  var createdAt: Date = Date.now
  var updatedAt: Date = Date.now
  var recipe: RecipeRecord?
  var diaryEntry: DiaryEntryRecord?

  init() {}
}
