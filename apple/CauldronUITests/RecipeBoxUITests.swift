#if os(iOS)
  import XCTest

  /// The app opens on the recipe box, and Settings is the only other place to go (#283).
  final class RecipeBoxUITests: XCTestCase {
    @MainActor
    func testOpensOnRecipesWithSettingsBeside() {
      let app = XCUIApplication()
      app.launchEnvironment["CAULDRON_UI_TEST_IN_MEMORY"] = "1"
      app.launch()

      // A cold simulator can take over ten seconds to open the app on the first test of a run.
      let recipes = app.buttons["book.closed"]
      XCTAssertTrue(recipes.waitForExistence(timeout: 20), app.debugDescription)
      XCTAssertTrue(recipes.isSelected, app.debugDescription)
      for gone in ["calendar", "basket", "chart.line.uptrend.xyaxis"] {
        XCTAssertFalse(app.buttons[gone].exists, gone)
      }

      let settings = app.buttons["gearshape"]
      XCTAssertTrue(settings.exists, app.debugDescription)
      settings.tap()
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

      let search = app.buttons["magnifyingglass"]
      XCTAssertTrue(search.waitForExistence(timeout: 20), app.debugDescription)
      search.tap()

      let field = app.searchFields.firstMatch
      XCTAssertTrue(field.waitForExistence(timeout: 5), app.debugDescription)
      XCTAssertTrue(field.isHittable, app.debugDescription)
    }
  }
#endif
