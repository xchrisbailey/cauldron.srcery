#if os(iOS)
  import XCTest

  /// The app opens on the recipe box, and Settings is the only other place to go (#283).
  final class RecipeBoxUITests: XCTestCase {
    // A missing tab bar would otherwise cascade into a string of follow-on failures.
    override func setUpWithError() throws {
      continueAfterFailure = false
    }

    @MainActor
    func testOpensOnRecipesWithSettingsBeside() {
      let app = XCUIApplication()
      app.launchEnvironment["CAULDRON_UI_TEST_IN_MEMORY"] = "1"
      app.launch()

      let tabs = Self.tabs(in: app)
      let recipes = tabs.recipes
      XCTAssertTrue(recipes.isSelected, app.debugDescription)

      tabs.settings.tap()
      XCTAssertTrue(tabs.settings.isSelected, app.debugDescription)
      recipes.tap()
      XCTAssertTrue(recipes.isSelected, app.debugDescription)
    }

    /// Picking the search tab shows its field straight away. Over a list of recipes the field
    /// used to sit collapsed in the navigation bar until the list was pulled down. The bug needs
    /// recipes, so the in-memory store is seeded with the demo ones.
    @MainActor
    func testSearchTabShowsItsField() {
      let app = XCUIApplication()
      app.launchEnvironment["CAULDRON_UI_TEST_IN_MEMORY"] = "1"
      app.launchArguments += ["-seed"]
      app.launch()

      Self.tabs(in: app).search.tap()

      let field = app.searchFields.firstMatch
      XCTAssertTrue(field.waitForExistence(timeout: 5), app.debugDescription)
      XCTAssertTrue(field.isHittable, app.debugDescription)
    }

    /// The tab bar's buttons, found by their place in the bar: Recipes, Settings, then the search
    /// tab. Identifiers can't find them: SwiftUI doesn't reliably carry an identifier from a `Tab`
    /// or its label onto the system's tab button, and on some launches it never arrives (#352).
    /// Exactly three buttons also means no other section has come back. iPhone only: a full-width
    /// iPad shows a sidebar instead of a tab bar.
    @MainActor
    private static func tabs(
      in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) -> (recipes: XCUIElement, settings: XCUIElement, search: XCUIElement) {
      let buttons = app.tabBars.firstMatch.buttons
      // A cold simulator can take over ten seconds to open the app on the first test of a run.
      XCTAssertTrue(
        buttons.element(boundBy: 2).waitForExistence(timeout: 20), app.debugDescription,
        file: file, line: line)
      XCTAssertEqual(buttons.count, 3, app.debugDescription, file: file, line: line)
      return (buttons.element(boundBy: 0), buttons.element(boundBy: 1), buttons.element(boundBy: 2))
    }
  }
#endif
