import CauldronKit
import Foundation
import TearPBT
import TearPBTSwiftTesting
import Testing

@Suite("Ingredient properties")
struct IngredientProperties {
  /// Pieces of ingredient lines, including the awkward ones: zero denominators, reversed
  /// ranges, glued fractions, parentheses and bullets.
  static let line: Gen<String> = Gen.tuple(
    Gen.array(
      Gen.oneOf(
        [
          "1", "2", "10", "0", "1/2", "1/0", "0/0", "½", "1½", "1 ½", "1-2", "2–1", "3 to 2", "1.5",
          ".5", "1e400", "99999999999999999999", "1,5", "⅓", "½-1", "2 x 400g",
          "cup", "cups", "tbsp", "T", "t", "g", "oz", "fl oz", "pinch", "dozen", "large",
          "(", ")", "(190g)", "(optional)", "(1-2 cups)", ",", "-", "/", "%", "•", "#", ":",
          "flour", "salt", "of", "x", "and", "or", "a", "an",
        ].map { Gen.constant($0) }),
      minLength: 1, maxLength: 7),
    Gen.bool(p: 0.8)
  ).map { tokens, spaced in tokens.joined(separator: spaced ? " " : "") }

  /// Whatever is typed or imported, a parsed line keeps the original and only holds quantities
  /// the schema accepts.
  @Test(.tearProperty())
  func parsedLinesAreValid() throws {
    try checkProperty(Self.line) { cx, line in
      let parsed = parseIngredientLine(line)
      cx.collect(parsed.quantity == nil ? "no amount" : "amount")
      try cx.assert(parsed.original == line, "the original line changed")
      try cx.assert(
        parsed.isValid,
        "\(line.debugDescription) parsed to \(String(describing: parsed.quantity)), "
          + "alt \(String(describing: parsed.alt))")
    }
  }

  /// A heading read from a line, written back as a markdown heading, reads as itself, and the
  /// lines under it take it as their section.
  @Test(.tearProperty())
  func headingsAreStable() throws {
    let prefix = Gen.constantFrom("", "## ", "**", "- ")
    let words = Gen.constantFrom(
      "For the sauce", "Dressing", "To serve", "**Crust**", "FOR THE CRUST", "# Top", "Sauce:",
      "1 onion", "🍋 Lemon", "_Glaze_", "A: B", "Topping (optional)", "Salt & pepper")
    let suffix = Gen.constantFrom("", ":", "：", " :", "**", " #", " 🍋")
    try checkProperty(Gen.tuple(prefix, words, suffix)) { cx, parts in
      let line = parts.0 + parts.1 + parts.2
      guard let heading = readHeading(line) else { return }
      cx.collect(parts.0.isEmpty ? "plain" : parts.0)
      let again = readHeading("## " + heading)
      try cx.assert(
        again == heading,
        "\(line.debugDescription) heads \(heading), written back reads \(String(describing: again))"
      )
      let block = readIngredientBlock(["## " + heading, "1 cup flour"])
      try cx.assert(block.first?.section == heading, "the line under it lost its section")
    }
  }
}
