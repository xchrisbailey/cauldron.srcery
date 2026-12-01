#if os(iOS)
  import XCTest

  /// The app opens on the recipe box, and Settings is the only other place to go (#283).
  final class RecipeBoxUITests: XCTestCase {
    @MainActor
    func testOpensOnRecipesWithSettingsBeside() {
      let app = XCUIApplication()
      app.launchEnvironment["CAULDRON_UI_TEST_IN_MEMORY"] = "1"
      app.launch()

      let recipes = app.buttons["book.closed"]
      XCTAssertTrue(recipes.waitForExistence(timeout: 10), app.debugDescription)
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
  }
#endif
