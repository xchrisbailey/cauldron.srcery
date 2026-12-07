import CauldronKit
import Foundation
import SwiftData
import Testing

@testable import Cauldron
@testable import CauldronImports

/// Payloads 0.4.2 wrote, before the macro estimate came back to imports and the share sheet
/// (#314). The JSON is written out as 0.4.2's encoders wrote it: no `estimatedMacros` and no
/// `estimateOnSave` in the draft. Every one must still be read, and none deleted as unreadable.
@MainActor
@Suite("0.4.2 payloads with the macro estimate back")
struct ShareMacroCompatTests {
  private let container: ModelContainer
  private let context: ModelContext
  private let root: URL

  init() throws {
    container = try CauldronStore.container(.inMemory)
    context = ModelContext(container)
    root = FileManager.default.temporaryDirectory.appending(
      path: "ShareMacroCompatTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
  }

  private func folder(_ name: String) throws -> URL {
    let url = root.appending(path: name, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
  }

  private func tidy() { try? FileManager.default.removeItem(at: root) }

  private let id = UUID(uuidString: "6F1C2B0A-3D4E-4F50-8A61-7B8C9D0E1F20") ?? UUID()

  /// A `KeptDraft` as 0.4.2 encoded it: every key it had, and nothing it didn't. A page's
  /// published numbers were in the fields as well as in `pageMacros`.
  private static func keptDraft(published: Bool = false) -> String {
    let (calories, protein, carbs, fat) = published ? ("350", "20", "30", "10") : ("", "", "", "")
    return """
      {"version":1,"title":"Shakshuka","summary":"","servings":"4","prepMinutes":"10",\
      "cookMinutes":"","totalMinutes":"","calories":"\(calories)","protein":"\(protein)",\
      "carbs":"\(carbs)","fat":"\(fat)",\
      "sourceURL":"https:\\/\\/eats.example\\/shakshuka","notes":"","tags":["Eggs"],\
      "ingredients":[{"heading":false,"text":"2 tbsp olive oil","parsed":{"quantity":{"min":2},\
      "unit":"tbsp","item":"olive oil","optional":false,"original":"2 tbsp olive oil"},\
      "corrected":false},{"heading":false,"text":"6 large eggs","corrected":false}],\
      "steps":[{"text":"Simmer for 10 minutes.","timerSet":false}]}
      """
  }

  /// A `FinishedRecipe` as 0.4.2's share sheet left it, with the page's published numbers.
  private var finishedRecipe: String {
    """
    {"version":1,"id":"\(id.uuidString)","sharedAt":786000000,"draft":\(Self.keptDraft(published: true)),\
    "source":{"platform":"web","author":"Ada Cook","siteName":"Eats","fetchedAt":785999990,\
    "rough":false},"pageMacros":{"calories":350,"protein":20,"carbs":30,"fat":10},\
    "coverLink":"https:\\/\\/eats.example\\/img\\/shakshuka.jpg"}
    """
  }

  /// A finished recipe from a page that published nothing: 0.4.2 had no estimate to carry.
  private var finishedWithoutMacros: String {
    """
    {"version":1,"id":"\(id.uuidString)","sharedAt":786000000,"draft":\(Self.keptDraft()),\
    "source":{"platform":"web","rough":false}}
    """
  }

  /// A `RetainedSharedDraft` as 0.4.2's share sheet kept it for Continue in Cauldron.
  private var retainedDraft: String {
    """
    {"version":1,"id":"\(id.uuidString)","item":{"id":"\(id.uuidString)",\
    "url":"https:\\/\\/eats.example\\/shakshuka","sharedAt":786000000},"status":"editing",\
    "parsed":\(finishedRecipe),"photoRemoved":false,"review":["servings"],\
    "flagged":[false,true],"stepFlags":[false],"ingredientsLocked":false,"stepsLocked":false}
    """
  }

  @discardableResult
  private func write(_ json: String, to folder: URL) throws -> URL {
    let file = folder.appending(path: "\(id.uuidString).json")
    try Data(json.utf8).write(to: file)
    return file
  }

  @Test func aKeptDraftFrom042IsReadAndNotRemoved() throws {
    defer { tidy() }
    let url = try folder("kept").appending(path: "ConjureDraft.json")
    try Data(Self.keptDraft().utf8).write(to: url)

    let kept = try #require(FileDraftKeeper(url: url).load())
    #expect(FileManager.default.fileExists(atPath: url.path))
    #expect(kept.estimatedMacros == nil && kept.estimateOnSave == nil)
    let draft = kept.draft
    #expect(draft.title == "Shakshuka")
    #expect(draft.ingredients.first?.parsed?.item == "olive oil")
    #expect(draft.ingredients.map(\.text) == ["2 tbsp olive oil", "6 large eggs"])
    #expect(draft.estimatedMacros == nil)
    #expect(!draft.estimateOnSave)
  }

  @Test func aFinishedRecipeFrom042IsReceivedWithItsPagesNumbers() throws {
    defer { tidy() }
    let finished = try folder("finished")
    let file = try write(finishedRecipe, to: finished)

    let pending = FinishedInbox.pending(from: finished)
    #expect(pending.count == 1)
    #expect(FileManager.default.fileExists(atPath: file.path))

    let received = FinishedRecipeReceiver.receive(
      from: finished, into: context, draftsFolder: try folder("drafts"),
      index: SavedLinksIndex(folder: nil))
    #expect(received.added == 1)
    let recipe = try #require(try context.fetch(FetchDescriptor<RecipeRecord>()).first)
    #expect(recipe.id == id)
    #expect(recipe.title == "Shakshuka")
    #expect(recipe.macros == Macros(calories: 350, protein: 20, carbs: 30, fat: 10))
    #expect(recipe.macrosSource == .page)
    // Published numbers stand: nothing is asked for.
    #expect(!recipe.macrosPending)
    #expect((recipe.aiJobs ?? []).isEmpty)
    // Its cover is still to fetch, so the file waits for that rather than being dropped.
    #expect(received.covers.map(\.link) == ["https://eats.example/img/shakshuka.jpg"])
  }

  @Test func aFinishedRecipeFrom042WithNoNumbersIsReceivedAndNotGuessedAt() throws {
    defer { tidy() }
    let finished = try folder("finished")
    try write(finishedWithoutMacros, to: finished)

    let received = FinishedRecipeReceiver.receive(
      from: finished, into: context, draftsFolder: try folder("drafts"),
      index: SavedLinksIndex(folder: nil))
    #expect(received.added == 1)
    let recipe = try #require(try context.fetch(FetchDescriptor<RecipeRecord>()).first)
    #expect(recipe.macros == .none)
    #expect(recipe.macrosSource == nil)
    // 0.4.2 never marked one to queue; Settings' estimate for every recipe covers it.
    #expect(!recipe.macrosPending)
    #expect(FinishedInbox.pending(from: finished).isEmpty)
  }

  @Test func aRetainedSharedDraftFrom042IsReadWholeAndNotSalvaged() throws {
    defer { tidy() }
    let retained = try folder("retained")
    let file = try write(retainedDraft, to: retained)
    let store = RetainedSharedDraftStore(folder: retained)

    let read = try #require(store.read(id))
    // Salvage keeps only the source and the raw bytes; a whole read keeps the parsed draft.
    #expect(read.recoveryEvidence == nil)
    #expect(read.status == .editing)
    #expect(read.item.url == "https://eats.example/shakshuka")
    let draft = try #require(read.recipeDraft)
    #expect(draft.title == "Shakshuka")
    #expect(draft.pageMacros == Macros(calories: 350, protein: 20, carbs: 30, fat: 10))
    #expect(draft.review == [.servings])
    #expect(draft.ingredients.map(\.flagged) == [false, true])
    #expect(!draft.estimateOnSave)
    #expect(store.all().map(\.id) == [id])
    #expect(FileManager.default.fileExists(atPath: file.path))
  }
}
