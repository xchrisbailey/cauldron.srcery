import CauldronKit
import Foundation
import Testing

/// The entities read the JSON shapes of the TypeScript schemas, so the web app's data and
/// fixtures keep their meaning. Dates are the numeric `Date` default here.
@Suite("Entity JSON")
struct EntityJSONTests {
  private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    try JSONDecoder().decode(type, from: Data(json.utf8))
  }

  private func roundTrip<T: Codable & Equatable>(_ value: T) throws -> T {
    try JSONDecoder().decode(T.self, from: JSONEncoder().encode(value))
  }

  private let id = "6F9619FF-8B86-D011-B42D-00C04FC964FF"

  @Test func importDraftWithoutMacros() throws {
    let draft = try decode(
      ImportDraft.self,
      """
      {"title":"Soup","description":null,"servings":4,"prepMinutes":10,"cookMinutes":null,
       "totalMinutes":null,"sourcePlatform":"web","sourceUrl":"https://example.com/soup",
       "sourceAuthor":null,"siteName":"Example","notes":null,"photoKey":null,"tags":["soup"],
       "ingredients":[{"line":"1 onion","section":null,"unsure":false}],
       "steps":[{"text":"Simmer.","section":null,"unsure":true}],
       "unsure":["servings","macros"]}
      """)
    #expect(draft.macros == nil)
    #expect(draft.sourcePlatform == .web)
    #expect(draft.unsure == [.servings, .macros])
    #expect(draft.steps.first?.unsure == true)
    #expect(try roundTrip(draft) == draft)
  }

  @Test func importJobFailure() throws {
    let job = try decode(
      ImportJob.self,
      """
      {"id":"\(id)","status":"failed","source":"text","sourceUrl":null,"draft":null,
       "failure":{"code":"noRecipe","message":"No recipe."},"duplicateOf":null,"recipeId":null,
       "createdAt":780000000,"updatedAt":780000060}
      """)
    #expect(job.status == .failed)
    #expect(job.failure?.code == .noRecipe)
    #expect(job.createdAt == Date(timeIntervalSinceReferenceDate: 780_000_000))
  }

  @Test func recipeSummaryAndRecipe() throws {
    let recipe = try decode(
      Recipe.self,
      """
      {"id":"\(id)","title":"Dal","description":null,"servings":4,"prepMinutes":10,
       "cookMinutes":30,"totalMinutes":40,"photoKey":null,
       "macros":{"calories":null,"protein":null,"carbs":null,"fat":null},
       "tags":[{"id":"\(id)","name":"Indian","kind":"cuisine"}],"lastCookedOn":"2026-09-30",
       "createdAt":780000000,"updatedAt":780000000,"sourcePlatform":"manual","sourceUrl":null,
       "sourceAuthor":null,"notes":null,
       "ingredients":[{"section":null,"quantity":{"min":1,"max":null},"unit":"cup",
         "item":"lentils","note":null,"optional":false,"alt":null,"original":"1 cup lentils",
         "itemKey":"lentil"}],
       "steps":[{"section":null,"text":"Boil for 25 minutes.","timerSeconds":1500}],
       "deletedAt":null}
      """)
    #expect(recipe.lastCookedOn == LocalDate("2026-09-30"))
    #expect(recipe.tags.first?.kind == .cuisine)
    #expect(recipe.steps.first?.timerSeconds == 1500)
    #expect(recipe.macros == Macros.none)
    #expect(try roundTrip(recipe) == recipe)
  }

  @Test func extractedRecipeStartsEmpty() {
    let empty = ExtractedRecipe.empty
    #expect(empty.title == nil)
    #expect(empty.ingredients.isEmpty)
    #expect(empty.steps.isEmpty)
    #expect(empty.unsure.isEmpty)
    #expect(empty.macros == nil)
  }

  @Test func limitsMatchTheReference() {
    #expect(RecipeLimits.servings == 1000)
    #expect(RecipeLimits.minutes == 20_160)
    #expect(RecipeLimits.timerSeconds == 259_200)
  }
}
