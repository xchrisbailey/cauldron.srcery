import Foundation
import Testing

@testable import CauldronKit

// What hostile pages and responses must not be able to do on a phone: run the reader for
// seconds, make it quadratic, or hand the app a link or a character it shouldn't trust.

private func seconds(_ work: () throws -> Void) rethrows -> Double {
  let clock = ContinuousClock()
  let start = clock.now
  try work()
  let elapsed = start.duration(to: clock.now)
  return Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
}

// MARK: The final link

/// A fetcher that reports whatever final link it is told to.
private struct ReportsURL: PageFetcher {
  let finalURL: String
  func fetch(_ request: FetchRequest) async throws(FetchError) -> FetchedPage {
    FetchedPage(
      bytes: Data("<html><body><p>hi</p></body></html>".utf8), contentType: "text/html",
      url: finalURL)
  }
}

@Suite("The link a response reports")
struct FinalURLTests {
  @Test(arguments: [
    "javascript:alert(1)", "file:///etc/hosts", "ftp://cook.example/x", "garbage", "",
    "data:text/html,hi", "//cook.example/x", "https://u:p@cook.example/x",
    "https://cook.example:99999/x", "https:///",
  ])
  func refusesAFinalLinkThatIsNotAnHTTPLinkWithoutCredentials(finalURL: String) async {
    await #expect(throws: DistillError.failed(.blocked)) {
      try await Distill.url(
        "https://cook.example/p", fetcher: ReportsURL(finalURL: finalURL), extractor: nil)
    }
  }

  @Test func refusesItForASharedPostToo() async {
    await #expect(throws: DistillError.failed(.blocked)) {
      try await Distill.url(
        "https://vm.tiktok.com/ZMabc123/", fetcher: ReportsURL(finalURL: "javascript:alert(1)"),
        extractor: nil)
    }
  }
}

// MARK: Backtracking

@Suite("Durations")
struct DurationTests {
  /// The reference's `DURATION`, as it was ported at first: kept here to compare the scanner
  /// that replaced it on short inputs. It is exponential on a long failing line.
  private static let oracle = JSRegex(
    "^(?:about\(JS.s)+|approx\\.?\(JS.s)+)?[0-9½¼¾.,\(JS.space)\\-–]+"
      + "(?:\(JS.s)*(?:hours?|hrs?|h|minutes?|mins?|m|seconds?|secs?|and|to)\(JS.endWord)"
      + "[0-9½¼¾.,\(JS.space)\\-–]*)*\\z", ignoreCase: true)

  @Test func agreesWithTheReferencePatternOnGeneratedLines() {
    let pieces = [
      "10", "1½", "2.5", " ", "  ", "-", "–", "min", "mins", "minutes", "h", "hr", "hours", "m",
      "s", "sec", "and", "to", "about", "approx", "approx.", "x", "_", ",", ".", "½", "\u{00A0}",
      "MIN", "Hours", "ms", "10m", "30",
    ]
    var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
    func next() -> Int {
      seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
      return Int(seed >> 33)
    }
    var disagreements: [String] = []
    for _ in 0..<30_000 {
      let line = (0..<(1 + next() % 7)).map { _ in pieces[next() % pieces.count] }.joined()
      if TextRecipe.isDuration(line) != Self.oracle.test(line) { disagreements.append(line) }
    }
    #expect(disagreements.isEmpty, "\(disagreements.prefix(10))")
  }

  static let pinned: [JSONValue] = (try? Fixtures.json("pinned/durations.json").items) ?? []

  @Test(arguments: pinned)
  func readsTimeLinesLikeTheReference(entry: JSONValue) throws {
    let duration = try #require(entry["duration"].string)
    let text =
      "Prep: \(duration)\nCook: \(duration)\nBake: \(duration)\nIngredients\n1 egg\nMethod\nCook it."
    let got: JSONValue =
      TextRecipe.read(text).map {
        .object([
          "clarity": .string($0.clarity == .clear ? "clear" : "rough"), "recipe": .of($0.recipe),
        ])
      } ?? .null
    expectSame(got, entry["reading"], "duration \(duration.debugDescription)")
  }

  // Each check times 2,000 and 16,000 tokens, or 3,000 and 24,000: milliseconds for a linear
  // reader, and few enough that a quadratic one fails within seconds rather than hanging the suite.
  private static func recipe(withATimeLineOf tokens: Int) -> String {
    "Prep: 1 " + String(repeating: "m ", count: tokens) + "x"
      + "\n\nIngredients\n1 egg\n\nMethod\nCook it."
  }

  // Each run checks what it read, so a run that fails fast (too large, say) fails the test
  // instead of passing as quick.
  @Test func aLineOfShortUnitWordsThatFailsTheEndIsLinear() async throws {
    await expectLinear("TextRecipe.read", from: 2_000) {
      let read = TextRecipe.read(Self.recipe(withATimeLineOf: $0))
      #expect(read?.recipe.ingredients.map(\.line) == ["1 egg"])
    }
    // From 3,000, the most `textMax` allows at 8× (48,000 characters), so the timed reading is
    // as long as it can be next to the call's fixed async cost.
    try await expectLinear("Distill.text", from: 3_000) {
      let distilled = try await Distill.text(Self.recipe(withATimeLineOf: $0), extractor: nil)
      #expect(distilled.draft.ingredients.map(\.line) == ["1 egg"])
    }
  }

  @Test func theScannerItselfIsLinear() async {
    await expectLinear("TextRecipe.isDuration", from: 2_000) {
      #expect(!TextRecipe.isDuration(String(repeating: "1 m ", count: $0) + "x"))
    }
  }
}

@Suite("Pathological text")
struct PathologicalTextTests {
  private func check(_ label: String, _ text: String, limit: Double = 5) {
    let took = seconds {
      for kind in [ExtractKind.text, .caption, .page] { _ = Distill.planText(text, kind: kind) }
    }
    #expect(took < limit, "\(label) took \(took)s")
  }

  @Test func decorationRunsThatDontReachTheEnd() {
    check("dashes", String(repeating: "- ", count: 24_000) + "x")
    check("spaces", "Ingredients\n" + String(repeating: " ", count: 40_000) + "x")
    check("stars", String(repeating: "*", count: 45_000) + "x")
    check("emoji", String(repeating: "✨", count: 20_000) + "x")
  }

  @Test func separatorsAndUnitsInOneLine() {
    check("pipes", "Serves " + String(repeating: "| ", count: 20_000) + "x")
    check("commas", "Prep " + String(repeating: ",", count: 40_000) + "x")
    check("spaces", "Prep: 5 min" + String(repeating: " ", count: 40_000) + "x")
  }

  /// The ingredient and step counts of what each kind of text reads as, clear or rough.
  private static func counts(_ text: String) -> [[Int]] {
    [ExtractKind.text, .caption, .page].map { kind in
      let recipe: ExtractedRecipe? =
        switch Distill.planText(text, kind: kind) {
        case .clear(let recipe): recipe
        case .needsModel(_, let rough): rough
        }
      return recipe.map { [$0.ingredients.count, $0.steps.count] } ?? []
    }
  }

  // A growth guard, not a budget (#368): the old 5 s limit was 7× or more what these took, so it
  // only ever caught a reader that grows faster than its text. Each check expects what it read,
  // so a reader that gives up early fails instead of passing as quick.
  @Test func manyLinesOfEveryKind() async {
    func reads(_ ingredients: Int, _ steps: Int) -> [[Int]] {
      Array(repeating: [ingredients, steps], count: 3)
    }
    // An ingredient and a step around the blank lines, so there is a reading to check.
    await expectLinear("blank lines", from: 1_000) {
      let text = "Ingredients\n1 egg" + String(repeating: "\n", count: $0) + "Method\nCook it."
      #expect(Self.counts(text) == reads(1, 1))
    }
    await expectLinear("steps", from: 1_000) {
      let text = "Ingredients\n1 egg\nMethod\n1. a\n" + String(repeating: "b\n", count: $0)
      #expect(Self.counts(text) == reads(1, $0 + 1))
    }
    await expectLinear("numbered", from: 500) {
      let text =
        "Ingredients\n1 egg\nMethod\n"
        + (1...$0).map { "\($0 % 90). step" }.joined(separator: "\n")
      #expect(Self.counts(text) == reads(1, $0))
    }
    // With one short line under it, "Method" reads as a step, not a heading: two steps.
    await expectLinear("ingredients", from: 200) {
      let text = "Ingredients\n" + String(repeating: "1 egg\n", count: $0) + "Method\nx"
      #expect(Self.counts(text) == reads($0, 2))
    }
    await expectLinear("loose", from: 250) {
      #expect(Self.counts(String(repeating: "2 eggs\n\n", count: $0) + "stir") == reads($0, 1))
    }
    // A recipe after the line, so the check can see the line was read past.
    await expectLinear("colons", from: 1_000) {
      let text = String(repeating: "a: ", count: $0) + "\n\n2 eggs\n1 cup milk\n\nstir"
      #expect(Self.counts(text) == reads(2, 1))
    }
  }

  @Test func anInstagramDescriptionOfWhiteSpaceAndNumbers() {
    let spaces = "1" + String(repeating: " ", count: 7000) + "likes"
    let numbers = String(repeating: "1 ", count: 3500)
    let quotes = String(repeating: ": \"", count: 2600) + "x"
    for body in [spaces, numbers, quotes] {
      let html = "<meta property=\"og:description\" content=\"\(body)\">"
      #expect(
        seconds { _ = Social.fromOpenGraph(html, source: .instagram) } < 1.5,
        "\(body.prefix(12))")
    }
  }

  @Test func aLinkThatAlmostMatches() {
    let link = "https://" + String(repeating: "a", count: 2030) + " "
    #expect(seconds { _ = Distill.isAcceptedLink(link) } < 0.5)
  }
}

// MARK: Microdata

@Suite("Microdata scanning")
struct MicrodataScanTests {
  private static let imageLink = "https://cdn.example/dish.jpg"

  /// A recipe item with `nesting` elements of `prop`, each inside the last, around a "4". Image
  /// elements carry a link too, since an image is read from its element's link, not its text.
  private func page(nesting: Int, prop: String, tag: String = "div") -> String {
    let link = prop == "image" ? " href=\"\(Self.imageLink)\"" : ""
    return "<html><body><div itemscope itemtype=\"https://schema.org/Recipe\">"
      + (0..<nesting).map { _ in "<\(tag) itemprop=\"\(prop)\"\(link)>" }.joined() + "4"
      + (0..<nesting).map { _ in "</\(tag)>" }.joined() + "</div></body></html>"
  }

  /// Whether `recipe` holds what a page of nested `prop` says: the innermost "4". A list
  /// property is read only as far as the work budget allows, so fewer than the draft's limit of
  /// them come back, however deep the nesting: a time check can't see that budget go.
  private static func readsTheNesting(_ recipe: ExtractedRecipe?, _ prop: String) -> Bool {
    guard let recipe else { return false }
    return switch prop {
    case "name": recipe.title == "4"
    case "recipeIngredient":
      (1..<RecipeLimits.ingredients).contains(recipe.ingredients.count)
        && recipe.ingredients.allSatisfy { $0.line == "4" }
    case "recipeInstructions":
      (1..<RecipeLimits.steps).contains(recipe.steps.count)
        && recipe.steps.allSatisfy { $0.text == "4" }
    case "author": recipe.author == "4"
    case "recipeYield": recipe.servings == 4
    default: recipe.imageUrl == imageLink
    }
  }

  // A growth guard, not a budget (#368): the pass must stay linear in the nesting, and the work
  // budget caps the reading below it. The reading of the item is timed, not the HTML parse
  // before it (SwiftSoup takes about 10 µs per element, linear, and is not under this code's
  // control).
  @Test(arguments: [
    "name", "recipeIngredient", "recipeInstructions", "author", "image", "recipeYield",
  ])
  func nestedPropertiesAreReadInOnePass(prop: String) async throws {
    // The lists' reading runs to the work budget at any nesting, a fixed 0.05–0.15 s that hid a
    // quadratic pass at 500 (15× growth) and left it close to the line at 1,000 (28×).
    let small = ["recipeIngredient", "recipeInstructions"].contains(prop) ? 1_500 : 500
    var documents: [Int: HTMLDocument] = [:]
    for nesting in [small, small * 8] {
      documents[nesting] = HTMLDocument(page(nesting: nesting, prop: prop))
    }
    try await expectLinear("microdata \(prop)", from: small) { nesting in
      let document = try #require(documents[nesting])
      let recipe = SchemaOrg.microdataRecipe(document, base: "https://cook.example/x")
      let read = Self.readsTheNesting(recipe, prop)
      let (ingredients, steps) = (recipe?.ingredients.count ?? 0, recipe?.steps.count ?? 0)
      #expect(read, "\(nesting) nested \(prop): \(ingredients) ingredients, \(steps) steps")
    }
  }

  // A growth guard, not a budget (#368), through the whole page reader: the parse, the
  // microdata and the readable text all walk the nesting. From 1,500, as for the lists above:
  // the steps' reading is a fixed 0.15 s that hides a quadratic below that.
  // Untimed: every walk over the nesting must be a loop, not recursion, or a hostile page this
  // deep overflows the stack. The timed checks above stop at 12,000.
  @Test func anItemNestedFiftyThousandDeepIsRead() {
    let document = HTMLDocument(page(nesting: 50_000, prop: "recipeIngredient"))
    let recipe = SchemaOrg.microdataRecipe(document, base: "https://cook.example/x")
    #expect(Self.readsTheNesting(recipe, "recipeIngredient"))
  }

  @Test func nestedListsOfSteps() async throws {
    let small = 1_500
    var pages: [Int: String] = [:]
    for nesting in [small, small * 8] {
      pages[nesting] = page(nesting: nesting, prop: "recipeInstructions", tag: "ol")
    }
    try await expectLinear("nested lists of steps", from: small) { nesting in
      let html = try #require(pages[nesting])
      let reading = Distill.readPage(html: html, url: "https://cook.example/x")
      guard case .needsText(let request) = reading else {
        Issue.record("\(nesting) nested lists read as a complete recipe")
        return
      }
      #expect(request.text == "4")
      let steps = request.structured?.steps.map(\.text) ?? []
      #expect((1..<RecipeLimits.steps).contains(steps.count), "\(steps.count) steps")
      #expect(steps.allSatisfy { $0 == "4" })
    }
  }

  @Test func aNestedItemsPropertiesDontBelongToTheOuterOne() {
    let document = HTMLDocument(
      """
      <div itemscope itemtype="https://schema.org/Recipe">
        <span itemprop="name">Soup</span>
        <div itemprop="author" itemscope itemtype="https://schema.org/Person">
          <span itemprop="name">Ada</span>
          <span itemprop="recipeIngredient">not mine</span>
        </div>
        <span itemprop="recipeIngredient">1 onion</span>
      </div>
      """)
    let recipe = SchemaOrg.microdataRecipe(document, base: "https://cook.example/")
    #expect(recipe?.title == "Soup")
    #expect(recipe?.author == "Ada")
    #expect(recipe?.ingredients.map(\.line) == ["1 onion"])
  }
}

// MARK: Image links

@Suite("Image links")
struct ImageLinkTests {
  private func distill(head: String = "", body: String = "", ld: String? = nil) async throws
    -> Distilled
  {
    let recipe =
      ld ?? """
        {"@type":"Recipe","name":"Dal","recipeIngredient":["1 cup lentils"],"recipeInstructions":["Simmer."]}
        """
    let fetcher = FakeFetcher([
      "https://cook.example/p": .html(
        body, head: head + "<script type=\"application/ld+json\">\(recipe)</script>")
    ])
    return try await Distill.url("https://cook.example/p", fetcher: fetcher, extractor: nil)
  }

  @Test(arguments: [
    "javascript:alert(1)", "file:///etc/passwd", "data:image/png;base64,AAAA",
    "ftp://x.example/i.png",
    "https://u:p@cdn.example/i.png", "https://user@cdn.example/i.png", "  ", "http://",
  ])
  func aPagesOpenGraphImageIsHttpOrNothing(link: String) async throws {
    let got = try await distill(head: "<meta property=\"og:image\" content=\"\(link)\">")
    #expect(got.imageUrl == nil)
  }

  @Test(arguments: [
    "javascript:alert(1)", "file:///etc/passwd", "https://u:p@cdn.example/i.png",
  ])
  func aJSONLDImageIsHttpOrNothing(link: String) async throws {
    let got = try await distill(
      ld: """
        {"@type":"Recipe","name":"Dal","image":"\(link)","recipeIngredient":["1 cup lentils"],"recipeInstructions":["Simmer."]}
        """)
    #expect(got.imageUrl == nil)
    let object = try await distill(
      ld: """
        {"@type":"Recipe","name":"Dal","image":{"@type":"ImageObject","url":"\(link)"},"recipeIngredient":["1 cup lentils"],"recipeInstructions":["Simmer."]}
        """)
    #expect(object.imageUrl == nil)
  }

  @Test func aMicrodataImageIsHttpOrNothing() async throws {
    for link in ["javascript:alert(1)", "https://u:p@cdn.example/i.png"] {
      let fetcher = FakeFetcher([
        "https://cook.example/p": .html(
          """
          <div itemscope itemtype="https://schema.org/Recipe"><h1 itemprop="name">Dal</h1>
          <img itemprop="image" src="\(link)"><li itemprop="recipeIngredient">1 cup lentils</li>
          <div itemprop="recipeInstructions"><p>Simmer.</p></div></div>
          """)
      ])
      let got = try await Distill.url("https://cook.example/p", fetcher: fetcher, extractor: nil)
      #expect(got.extractor == .microdata)
      #expect(got.imageUrl == nil, "\(link)")
    }
  }

  @Test func aGoodImageStillComesThroughAndRelativeOnesAreResolved() async throws {
    let good = try await distill(head: "<meta property=\"og:image\" content=\"/img/a.png\">")
    #expect(good.imageUrl == "https://cook.example/img/a.png")
  }

  private let tiktok = "https://www.tiktok.com/@a/video/7300000000000000001"
  private let caption = "Rice\n\nIngredients\n- 1 cup rice\n\nMethod\n1. Cook it."

  @Test(arguments: ["file:///etc/passwd", "javascript:alert(1)", "https://u:p@t.example/c.jpg"])
  func anOEmbedThumbnailIsHttpOrNothing(link: String) async throws {
    let fetcher = FakeFetcher([
      oEmbedLink(tiktok): .json(
        #"{"title":"\#(caption.replacingOccurrences(of: "\n", with: "\\n"))","thumbnail_url":"\#(link)"}"#
      )
    ])
    let got = try await Distill.url(tiktok, fetcher: fetcher, extractor: nil)
    #expect(got.draft.title == "Rice")
    #expect(got.imageUrl == nil)
  }

  @Test(arguments: ["file:///etc/passwd", "javascript:alert(1)", "https://u:p@t.example/c.jpg"])
  func aPostPagesOpenGraphImageIsHttpOrNothing(link: String) async throws {
    let fetcher = FakeFetcher([
      "https://www.instagram.com/reel/Cxyz123/": .html(
        "",
        head: """
          <meta property="og:description" content="1 likes, 2 comments - ada on May 2, 2026: &quot;Rice&#10;&#10;Ingredients&#10;- 1 cup rice&#10;&#10;Method&#10;1. Cook it.&quot;.">\
          <meta property="og:image" content="\(link)">
          """)
    ])
    let got = try await Distill.url(
      "https://www.instagram.com/reel/Cxyz123/", fetcher: fetcher, extractor: nil)
    #expect(got.draft.title == "Rice")
    #expect(got.imageUrl == nil)
  }

  @Test func theReadersTakeAnOptionalBase() {
    let html =
      #"<meta property="og:description" content="Rice"><meta property="og:image" content="/rel.jpg">"#
    #expect(
      Distill.readOpenGraph(html: html, source: .tiktok, base: "https://t.example/a")?.imageUrl
        == "https://t.example/rel.jpg")
    #expect(Distill.readOpenGraph(html: html, source: .tiktok)?.imageUrl == nil)
  }
}

private func oEmbedLink(_ url: String) -> String {
  var allowed = CharacterSet.alphanumerics
  allowed.insert(charactersIn: "-_.!~*'()")
  return
    "https://www.tiktok.com/oembed?url=\(url.addingPercentEncoding(withAllowedCharacters: allowed) ?? url)"
}

// MARK: Characters

@Suite("Control and bidirectional characters")
struct UnsafeCharacterTests {
  @Test func dropsThemFromEveryTextOfADraft() {
    let recipe = ExtractedRecipe(
      title: "Cake\u{202E}\u{0} X", description: "De\u{2066}sc\u{7}ription",
      author: "Ad\u{202A}a", siteName: "Si\u{85}te", tags: ["#ta\u{202D}g", "\u{202E}"],
      notes: "Line\u{202B} one\n\nline\u{9F} two",
      ingredients: [
        ExtractedLine(
          line: "2 cu\u{202E}ps flour\u{0}", section: "For\u{2069} dough", unsure: false)
      ],
      steps: [ExtractedStep(text: "Mix\u{1B}\u{202C} well.", section: "S\u{86}tep", unsure: false)])
    let draft = ImportDraft(
      reading: recipe,
      from: DraftSource(source: .web, sourceUrl: "https://cook.example/\u{202E}x\u{0}"))
    #expect(draft.title == "Cake X")
    #expect(draft.description == "Description")
    #expect(draft.sourceAuthor == "Ada")
    #expect(draft.siteName == "Site")
    #expect(draft.tags == ["tag"])
    #expect(draft.notes == "Line one\n\nline two")
    #expect(draft.ingredients.map(\.line) == ["2 cups flour"])
    #expect(draft.ingredients.map(\.section) == ["For dough"])
    #expect(draft.steps.map(\.text) == ["Mix well."])
    #expect(draft.steps.map(\.section) == ["Step"])
    #expect(draft.sourceUrl == "https://cook.example/x")
  }

  @Test func leavesOrdinaryRightToLeftTextAndEmojiAlone() {
    let hebrew = "עוגת שוקולד"
    let arabic = "كعكة الشوكولاتة"
    let family = "Family 👨‍👩‍👧 dinner"
    let combined = "Cre\u{0300}me bru\u{0302}le\u{0301}e"
    for title in [hebrew, arabic, family, combined] {
      let draft = ImportDraft(
        reading: ExtractedRecipe(title: title), from: DraftSource(source: .text, sourceUrl: nil))
      #expect(draft.title == title)
    }
  }

  @Test func keepsTheWhiteSpaceItAlreadyCollapses() {
    let draft = ImportDraft(
      reading: ExtractedRecipe(title: "A\tB\u{A0}C\u{B}D", notes: "x\ty\n\n\n\nz"),
      from: DraftSource(source: .text, sourceUrl: nil))
    #expect(draft.title == "A B C D")
    #expect(draft.notes == "x y\n\nz")
  }

  @Test func aTitleOfNothingButControlsIsMissing() {
    let draft = ImportDraft(
      reading: ExtractedRecipe(title: "\u{202E}\u{0}"),
      from: DraftSource(source: .text, sourceUrl: nil))
    #expect(draft.title.isEmpty)
    #expect(draft.unsure.contains(.title))
  }

  @Test func appliesToPastedAndFetchedTextAlike() async throws {
    let pasted = try await Distill.text(
      "Cake\u{202E}\u{0}\n\nIngredients\n1 cup fl\u{202E}our\n\nMethod\nMix\u{0} it.",
      extractor: nil)
    #expect(pasted.draft.title == "Cake")
    #expect(pasted.draft.ingredients.map(\.line) == ["1 cup flour"])
    #expect(pasted.draft.steps.map(\.text) == ["Mix it."])

    let name = "Cake\u{202E}\\u0000 X"
    let json = """
      {"@type":"Recipe","name":"\(name)","recipeIngredient":["1 cup fl\\u202Eour"],"recipeInstructions":["Mi\\u0007x."]}
      """
    let fetcher = FakeFetcher([
      "https://cook.example/p": .html(
        "", head: "<script type=\"application/ld+json\">\(json)</script>")
    ])
    let page = try await Distill.url("https://cook.example/p", fetcher: fetcher, extractor: nil)
    #expect(page.draft.title == "Cake X")
    #expect(page.draft.ingredients.map(\.line) == ["1 cup flour"])
    #expect(page.draft.steps.map(\.text) == ["Mix."])
  }
}
