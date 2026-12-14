import CauldronKit
import Foundation
import Testing

/// The `macromajor://log` link Cauldron hands Macro Major. Macro Major confirms the servings,
/// Meal and Day itself, so the link carries only the recipe's per-serving numbers.
@Suite("Macro Major link")
struct MacroMajorLinkTests {
  private struct Parts {
    let scheme: String?
    let host: String?
    let items: [String: String]
  }

  private func parts(_ url: URL) throws -> Parts {
    let components = try #require(
      URLComponents(url: url, resolvingAgainstBaseURL: false),
      "not a URL made of parts: \(url)")
    var items: [String: String] = [:]
    for item in components.queryItems ?? [] {
      items[item.name] = item.value
    }
    return Parts(scheme: components.scheme, host: components.host, items: items)
  }

  @Test func everyKnownMacroMakesALogLink() throws {
    let url = try #require(
      MacroMajorLink.url(
        title: "Dal",
        macros: Macros(calories: 420, protein: 21, carbs: 60, fat: 6),
        estimated: false))
    let link = try parts(url)
    #expect(link.scheme == MacroMajorLink.scheme)
    #expect(link.host == "log")
    #expect(
      link.items
        == [
          "name": "Dal", "calories": "420", "protein": "21", "carbs": "60", "fat": "6",
          "source": "cauldron",
        ])
  }

  @Test func partialMacrosSendOnlyWhatIsKnown() throws {
    let url = try #require(
      MacroMajorLink.url(
        title: "Dal", macros: Macros(calories: 420, protein: 21), estimated: false))
    let link = try parts(url)
    #expect(link.items["calories"] == "420")
    #expect(link.items["protein"] == "21")
    #expect(link.items["carbs"] == nil)
    #expect(link.items["fat"] == nil)
    #expect(link.items["source"] == "cauldron")
  }

  @Test func noMacrosAtAllMakesNoLink() {
    #expect(MacroMajorLink.url(title: "Dal", macros: .none, estimated: false) == nil)
    #expect(MacroMajorLink.url(title: "Dal", macros: Macros(), estimated: true) == nil)
  }

  @Test func zeroMacrosMakeNoLink() {
    #expect(
      MacroMajorLink.url(
        title: "Dal", macros: Macros(calories: 0, protein: 0, carbs: 0, fat: 0),
        estimated: false) == nil)
  }

  @Test func aKnownZeroRidesAlongsideAPositiveMacro() throws {
    let url = try #require(
      MacroMajorLink.url(
        title: "Dal", macros: Macros(calories: 0, protein: 21), estimated: false))
    let link = try parts(url)
    #expect(link.items["calories"] == "0")
    #expect(link.items["protein"] == "21")
  }

  @Test func negativeAndNonFiniteMacrosAreLeftOut() throws {
    let url = try #require(
      MacroMajorLink.url(
        title: "Dal",
        macros: Macros(
          calories: -10, protein: .nan, carbs: .infinity, fat: 6),
        estimated: false))
    let link = try parts(url)
    #expect(link.items["fat"] == "6")
    #expect(link.items["calories"] == nil)
    #expect(link.items["protein"] == nil)
    #expect(link.items["carbs"] == nil)
  }

  @Test func onlyNegativeOrNonFiniteMacrosMakeNoLink() {
    #expect(
      MacroMajorLink.url(
        title: "Dal", macros: Macros(calories: -10, protein: .nan, carbs: .infinity),
        estimated: false) == nil)
    #expect(
      MacroMajorLink.url(
        title: "Dal", macros: Macros(calories: -0.0), estimated: false) == nil)
  }

  @Test func estimatedMacrosSaySo() throws {
    let estimated = try #require(
      MacroMajorLink.url(title: "Dal", macros: Macros(calories: 420), estimated: true))
    #expect(try parts(estimated).items["estimated"] == "true")

    let manual = try #require(
      MacroMajorLink.url(title: "Dal", macros: Macros(calories: 420), estimated: false))
    #expect(try parts(manual).items["estimated"] == nil)
  }

  @Test func theTitleIsTrimmedAndOmittedWhenEmpty() throws {
    let trimmed = try #require(
      MacroMajorLink.url(title: "  Dal  ", macros: Macros(calories: 420), estimated: false))
    #expect(try parts(trimmed).items["name"] == "Dal")

    for title in ["", "   ", "\n"] {
      let unnamed = try #require(
        MacroMajorLink.url(title: title, macros: Macros(calories: 420), estimated: false))
      #expect(try parts(unnamed).items["name"] == nil, "\(title.debugDescription)")
    }
  }

  @Test func specialCharactersInTheTitleSurviveTheRoundTrip() throws {
    let title = "Mum's dal & rice 🍚 100% ready?"
    let url = try #require(
      MacroMajorLink.url(title: title, macros: Macros(calories: 420), estimated: false))
    #expect(try parts(url).items["name"] == title)
    for character in [" ", "🍚"] {
      #expect(!url.absoluteString.contains(character), "\(character) is not encoded")
    }
  }

  @Test func decimalsKeepTheirFractionAndWholeNumbersDropThePoint() throws {
    let url = try #require(
      MacroMajorLink.url(
        title: "Dal", macros: Macros(calories: 420, protein: 21.5, fat: 0.25),
        estimated: false))
    let link = try parts(url)
    #expect(link.items["calories"] == "420")
    #expect(link.items["protein"] == "21.5")
    #expect(link.items["fat"] == "0.25")
  }

  @Test func theLogInMacroMajorStringIsEveryday() {
    #expect(Copy.recipeView.logInMacroMajor == .plain("Log in Macro Major"))
    #expect(Copy.recipeView.logInMacroMajor.text(.magic) == "Log in Macro Major")
  }
}
