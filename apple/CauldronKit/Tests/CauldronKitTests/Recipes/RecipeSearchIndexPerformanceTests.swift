import CauldronKit
import Foundation
import Testing

/// A box of 1,000 recipes, searched as someone types. Every keystroke has a budget the search field
/// needs to feel instant. Building the index has a budget too, since the app rebuilds it on the main
/// thread whenever recipes change (`RecipeSearchCache`), and it has to grow linearly as the box and
/// its vocabulary grow. Budgets retry until met or out of time, so a busy machine can't fail them on
/// its own. They run one at a time: side by side they are busy work enough to hold up other suites'
/// timed async calls.
@Suite("RecipeSearchIndex at 1,000 recipes", .serialized)
struct RecipeSearchIndexPerformanceTests {
  /// A small repeatable generator, so the box is the same on every run.
  private struct Dice {
    var state: UInt64 = 0x9E37_79B9_7F4A_7C15

    mutating func roll(_ bound: Int) -> Int {
      state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
      return Int((state >> 33) % UInt64(bound))
    }

    mutating func pick(_ options: [String]) -> String { options[roll(options.count)] }
  }

  private static let foods = [
    "chicken", "beef", "pork", "lamb", "salmon", "cod", "tofu", "lentil", "chickpea", "rice",
    "noodle", "potato", "tomato", "onion", "garlic", "ginger", "carrot", "celery", "leek",
    "spinach", "kale", "broccoli", "cauliflower", "pumpkin", "squash", "mushroom", "pepper",
    "aubergine", "courgette", "cabbage", "apple", "pear", "banana", "lemon", "orange", "berry",
    "chocolate", "vanilla", "cinnamon", "walnut", "almond", "peanut", "coconut", "yoghurt",
    "cheese", "butter", "cream", "egg", "flour", "sugar", "honey", "basil", "thyme", "parsley",
    "coriander", "cumin", "paprika", "turmeric", "mustard", "vinegar",
  ]
  private static let dishes = [
    "soup", "stew", "curry", "salad", "risotto", "pie", "tart", "cake", "bread", "cookies",
    "pasta", "bake", "roast", "stir fry", "tacos", "burgers", "pancakes", "porridge",
    "dumplings", "casserole", "gratin", "fritters", "skewers", "wraps", "bowl",
  ]
  private static let styles = [
    "spicy", "creamy", "crispy", "smoky", "sticky", "slow cooked", "one pan", "quick", "easy",
    "roasted", "grilled", "baked", "fresh", "warm", "classic", "weeknight", "sunday",
  ]
  private static let tags = [
    "dinner", "lunch", "breakfast", "dessert", "vegan", "vegetarian", "freezer", "kids",
  ]

  /// Recipes with a title of three words, five to eight ingredients, up to three tags and a
  /// description of a dozen words or more.
  static func box(_ count: Int) -> [RecipeSearchIndex.Entry] {
    var dice = Dice()
    return (0..<count).map { number in
      let title = [
        dice.pick(styles), dice.pick(foods), dice.pick(dishes),
      ].joined(separator: " ")
      let items = (0..<(5 + dice.roll(4))).map { _ in "\(1 + dice.roll(4)) cups \(dice.pick(foods))"
      }
      let picked = (0..<(1 + dice.roll(3))).map { _ in dice.pick(tags) }
      let description = (0..<(12 + dice.roll(10))).map { _ in
        dice.pick([foods, dishes, styles][dice.roll(3)])
      }
      let document = ([title] + items + picked + description).joined(separator: " ")
      return RecipeSearchIndex.Entry(
        id: UUID(
          uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, UInt8(number >> 8), UInt8(number & 255), 1)),
        title: title, document: document)
    }
  }

  private static func prefixes(of word: String) -> [String] {
    (1...word.count).map { String(word.prefix($0)) }
  }

  /// The quietest time of each of `count` pieces of work, timed in rounds. Other tests run beside
  /// this one and slow a round down; the quietest of a piece is its least disturbed.
  ///
  /// Rounds go on until the slowest of the quietest times is under `limit` or `budget` has passed,
  /// so a busy machine gets more chances rather than a failure, and work that is really too slow
  /// fails once the budget is spent.
  private static func quietest(
    _ count: Int, under limit: Duration, budget: Duration = .seconds(3), _ work: (Int) -> Void
  ) -> (times: [Duration], rounds: Int) {
    let clock = ContinuousClock()
    let start = clock.now
    var times = [Duration](repeating: .seconds(Int64.max), count: count)
    var rounds = 0
    repeat {
      for piece in 0..<count { times[piece] = min(times[piece], clock.measure { work(piece) }) }
      rounds += 1
    } while times.contains(where: { $0 >= limit }) && start.duration(to: clock.now) < budget
    return (times, rounds)
  }

  /// Times each keystroke of `typed` and expects the slowest to be under the keystroke budget.
  private static func expectEachKeystroke(
    _ label: String, _ typed: [String], on index: RecipeSearchIndex,
    sourceLocation: SourceLocation = #_sourceLocation
  ) {
    var found = 0
    let (times, rounds) = quietest(typed.count, under: keystroke) {
      found &+= index.search(typed[$0]).count
    }
    // Using the results keeps the optimiser from dropping the searches it times.
    #expect(found > 0, sourceLocation: sourceLocation)
    let slowest = times.indices.max { times[$0] < times[$1] } ?? 0
    print(
      "RecipeSearchIndex \(label), 1,000 recipes: slowest keystroke \"\(typed[slowest])\" "
        + "\(times[slowest]), quietest of \(rounds) rounds")
    #expect(
      times[slowest] < keystroke, "\"\(typed[slowest])\" took \(times[slowest])",
      sourceLocation: sourceLocation)
  }

  // 2 ms a keystroke keeps typing instant with room to spare: a 120 Hz frame is 8 ms.
  private static let optimisedKeystroke = Duration.milliseconds(2)
  // Unoptimised builds (`make test-kit`) get 5 ms: their slowest keystroke is 3.5 ms, 0.6 ms at -O.
  private static let unoptimisedKeystroke = Duration.milliseconds(5)
  // `#if DEBUG` stays true under `swift test -Xswiftc -O`, so ask whether this build is optimised.
  private static let keystroke =
    _isDebugAssertConfiguration() ? unoptimisedKeystroke : optimisedKeystroke

  @Test func buildingTheIndexForAThousandRecipesFitsItsBudget() {
    let box = Self.box(1_000)
    var built = 0
    let (times, rounds) = Self.quietest(1, under: Self.build) { _ in
      built = RecipeSearchIndex(box).entries.count
    }
    #expect(built == 1_000)
    print("RecipeSearchIndex build, 1,000 recipes: \(times[0]), quietest of \(rounds) rounds")
    #expect(times[0] < Self.build)
  }

  // 100 ms keeps a main-thread rebuild short of a noticeable pause: about 6× the 16 ms -O build.
  private static let optimisedBuild = Duration.milliseconds(100)
  // Unoptimised builds get 250 ms: their quietest build is about 33 ms, and 126 ms under load.
  private static let unoptimisedBuild = Duration.milliseconds(250)
  private static let build = _isDebugAssertConfiguration() ? unoptimisedBuild : optimisedBuild

  // Growth catches what a budget at 1,000 recipes can't: work that grows faster than the box.
  // From 1,000, a quadratic adding 14 ms at 1,000 recipes fails (32×), well inside either build
  // budget (100 ms optimised, 250 ms unoptimised).
  @Test func buildingTheIndexGrowsLinearly() async {
    // A word of its own in each recipe, so the vocabulary grows with the box as a real one does.
    var dice = Dice(state: 0x2545_F491_4F6C_DD1D)
    let box = Self.box(8_000).map { entry in
      let word = String((0..<8).map { _ in Character(Unicode.Scalar(UInt8(97 + dice.roll(26)))) })
      return RecipeSearchIndex.Entry(
        id: entry.id, title: "\(entry.title) \(word)", document: "\(entry.document) \(word)")
    }
    await expectLinear("RecipeSearchIndex build", from: 1_000) { count in
      #expect(RecipeSearchIndex(Array(box.prefix(count))).entries.count == count)
    }
  }

  @Test func eachKeystrokeOfATypedWordFitsTheBudget() {
    let index = RecipeSearchIndex(Self.box(1_000))
    Self.expectEachKeystroke(
      "keystroke", Self.prefixes(of: "chicken") + Self.prefixes(of: "casserole"), on: index)
  }

  @Test func eachKeystrokeOfAMisspeltWordFitsTheBudget() {
    let index = RecipeSearchIndex(Self.box(1_000))
    Self.expectEachKeystroke("misspelt keystroke", Self.prefixes(of: "chikcen"), on: index)
  }

  @Test func eachKeystrokeOfAnotherNameFitsTheBudget() {
    // "eggplant" is another name for the box's aubergine, and "bell pepper" for its capsicum.
    let index = RecipeSearchIndex(Self.box(1_000))
    Self.expectEachKeystroke(
      "other-name keystroke", Self.prefixes(of: "eggplant") + Self.prefixes(of: "bell pepper"),
      on: index)
    #expect(index.search("eggplant").count == index.search("aubergine").count)
    #expect(index.search("eggplant").allSatisfy { $0.tier == .close })
  }

  @Test func eachKeystrokeOfAThreeWordMisspeltSearchFitsTheBudget() {
    let index = RecipeSearchIndex(Self.box(1_000))
    // Three words, so a recipe lacking one still matches, and the first is misspelt.
    Self.expectEachKeystroke(
      "three-word misspelt keystroke", Self.prefixes(of: "chikcen tomato casserole"), on: index)
  }

  @Test func theBoxIsBigEnoughToMatterAndTheKeystrokesFindThings() {
    let index = RecipeSearchIndex(Self.box(1_000))
    #expect(index.entries.count == 1_000)
    #expect(index.words.count > 100)
    #expect(index.search("c").count > 100)
    #expect(index.search("chicken").count > 10)
    #expect(index.search("chikcen").count == index.search("chicken").count)
    #expect(index.search("chikcen").allSatisfy { $0.tier == .close })
    let partial = index.search("chikcen tomato casserole")
    #expect(partial.contains { $0.tier == .partial })
    #expect(partial.allSatisfy { $0.tier != .exact })
  }
}
