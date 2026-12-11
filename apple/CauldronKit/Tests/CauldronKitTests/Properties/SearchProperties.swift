import CauldronKit
import Foundation
import TearPBT
import TearPBTSwiftTesting
import Testing

@Suite("Search properties")
struct SearchProperties {
  static let vocabulary = Gen.constantFrom(
    "Pasta", "pasta", "tomato", "Tomatoes", "chopped", "spring onion", "Chili", "bean", "beans",
    "gluten-free", "Bread", "pie", "Pie", "berries", "the", "Soup", "running", "100g")

  static let box: Gen<[RecipeSearchIndex.Entry]> = {
    let phrase = Gen.array(vocabulary, minLength: 1, maxLength: 3).map {
      $0.joined(separator: " ")
    }
    let entry = Gen.tuple(phrase, phrase).map { title, extra in
      RecipeSearchIndex.Entry(id: UUID(), title: title, document: title + " " + extra)
    }
    return Gen.array(entry, minLength: 1, maxLength: 5)
  }()

  static let query: Gen<String> = Gen.frequency([
    (
      weight: 3,
      gen: Gen.array(vocabulary, minLength: 1, maxLength: 2).map { $0.joined(separator: " ") }
    ),
    (weight: 2, gen: Gen.tuple(vocabulary, Gen.int(in: 1...4)).map { String($0.prefix($1)) }),
    // A piece of a title across a word boundary: "sta tom".
    (
      weight: 1,
      gen: Gen.tuple(vocabulary, vocabulary).map {
        String($0.suffix(3)) + " " + String($1.prefix(3))
      }
    ),
  ])

  /// The index's exact results are the recipes `RecipeSearch.Query` says match, each once.
  @Test(.tearProperty())
  func exactResultsAgreeWithQuery() throws {
    try checkProperty(Gen.tuple(Self.box, Self.query)) { cx, input in
      let (entries, text) = input
      let results = RecipeSearchIndex(entries).search(text)
      let ids = results.map(\.id)
      try cx.assert(Set(ids).count == ids.count, "a recipe came back twice")
      let exact = Set(results.filter { $0.tier == .exact }.map(\.id))
      let query = RecipeSearch.Query(text)
      let expected = Set(
        entries.filter { query.matches(title: $0.title, document: $0.document) }.map(\.id))
      cx.collect(exact.isEmpty ? "none" : "some")
      let titles = { (ids: Set<UUID>) in entries.filter { ids.contains($0.id) }.map(\.title) }
      try cx.assert(
        exact == expected,
        "\(text.debugDescription): the index found \(titles(exact)), Query matches \(titles(expected))"
      )
    }
  }

  /// Adding recipes to the box never loses an exact result.
  @Test(.tearProperty())
  func addingRecipesKeepsExactResults() throws {
    try checkProperty(Gen.tuple(Self.box, Self.box, Self.query)) { cx, input in
      let (box, more, text) = input
      func exact(_ entries: [RecipeSearchIndex.Entry]) -> Set<UUID> {
        Set(RecipeSearchIndex(entries).search(text).filter { $0.tier == .exact }.map(\.id))
      }
      try cx.assert(
        exact(box).isSubset(of: exact(box + more)), "\(text.debugDescription) lost results")
    }
  }
}
