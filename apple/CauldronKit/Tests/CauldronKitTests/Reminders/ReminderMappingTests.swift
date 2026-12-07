import CauldronKit
import Foundation
import Testing

@Suite("Reminder ingredient mapping")
struct ReminderMappingTests {
  private func makeIngredient(
    section: String? = nil,
    quantity: Quantity? = nil,
    unit: UnitCode? = nil,
    item: String,
    note: String? = nil,
    optional: Bool = false,
    alt: AltMeasure? = nil,
    original: String? = nil
  ) -> Ingredient {
    Ingredient(
      section: section,
      quantity: quantity,
      unit: unit,
      item: item,
      note: note,
      optional: optional,
      alt: alt,
      original: original ?? item,
      itemKey: ingredientKey(item)
    )
  }

  private func parsedIngredient(
    _ line: String,
    section: String? = nil
  ) -> Ingredient {
    let parsed = parseIngredientLine(line)
    return Ingredient(
      section: section,
      quantity: parsed.quantity,
      unit: parsed.unit,
      item: parsed.item,
      note: parsed.note,
      optional: parsed.optional,
      alt: parsed.alt,
      original: parsed.original,
      itemKey: ingredientKey(parsed.item)
    )
  }

  // MARK: - Cup / cups expansion

  @Test func formatsCupAndCupsBasedOnFormattedAmount() throws {
    let ml250 = makeIngredient(quantity: Quantity(min: 250, max: nil), unit: .ml, item: "stock")
    let mlPreview = try #require(
      ReminderIngredientPreview(
        ingredient: ml250, recipeTitle: "Risotto", factor: 1, system: .us)
    )
    #expect(mlPreview.measure == "1 cup")

    let oneAndHalf = makeIngredient(
      quantity: Quantity(min: 1.5, max: nil), unit: .cup, item: "flour")
    let oneAndHalfPreview = try #require(
      ReminderIngredientPreview(
        ingredient: oneAndHalf, recipeTitle: "Bread", factor: 1, system: .asWritten)
    )
    #expect(oneAndHalfPreview.measure == "1 ½ cups")

    let halfCup = makeIngredient(quantity: Quantity(min: 0.5, max: nil), unit: .cup, item: "milk")
    let halfPreview = try #require(
      ReminderIngredientPreview(
        ingredient: halfCup, recipeTitle: "Pancakes", factor: 1, system: .asWritten)
    )
    #expect(halfPreview.measure == "½ cup")

    let threeQuarters = makeIngredient(
      quantity: Quantity(min: 0.75, max: nil), unit: .cup, item: "sugar")
    #expect(
      ReminderIngredientPreview(
        ingredient: threeQuarters, recipeTitle: "Cake", factor: 1, system: .asWritten)?.measure
        == "¾ cup"
    )

    let quarter = makeIngredient(
      quantity: Quantity(min: 0.25, max: nil), unit: .cup, item: "butter")
    #expect(
      ReminderIngredientPreview(
        ingredient: quarter, recipeTitle: "Cake", factor: 1, system: .asWritten)?.measure
        == "¼ cup"
    )

    let twoCups = makeIngredient(quantity: Quantity(min: 2, max: nil), unit: .cup, item: "broth")
    #expect(
      ReminderIngredientPreview(
        ingredient: twoCups, recipeTitle: "Soup", factor: 1, system: .asWritten)?.measure
        == "2 cups"
    )

    let rangeCups = makeIngredient(quantity: Quantity(min: 1, max: 2), unit: .cup, item: "water")
    #expect(
      ReminderIngredientPreview(
        ingredient: rangeCups, recipeTitle: "Soup", factor: 1, system: .asWritten)?.measure
        == "1–2 cups"
    )

    let halfToThreeQuarters = makeIngredient(
      quantity: Quantity(min: 0.5, max: 0.75), unit: .cup, item: "stock")
    #expect(
      ReminderIngredientPreview(
        ingredient: halfToThreeQuarters, recipeTitle: "Soup", factor: 1, system: .asWritten)?
        .measure == "½–¾ cup"
    )

    let halfToOne = makeIngredient(
      quantity: Quantity(min: 0.5, max: 1), unit: .cup, item: "milk")
    #expect(
      ReminderIngredientPreview(
        ingredient: halfToOne, recipeTitle: "Sauce", factor: 1, system: .asWritten)?.measure
        == "½–1 cup"
    )

    let threeQuartersToOneAndHalf = makeIngredient(
      quantity: Quantity(min: 0.75, max: 1.5), unit: .cup, item: "cream")
    #expect(
      ReminderIngredientPreview(
        ingredient: threeQuartersToOneAndHalf, recipeTitle: "Soup", factor: 1, system: .asWritten)?
        .measure == "¾–1 ½ cups"
    )

    #expect(ReminderIngredientPreview.cupUnit(forAmount: "0.5") == "cup")
    #expect(ReminderIngredientPreview.cupUnit(forAmount: "1") == "cup")
    #expect(ReminderIngredientPreview.cupUnit(forAmount: "⅛") == "cup")
    #expect(ReminderIngredientPreview.cupUnit(forAmount: "⅞") == "cup")
    #expect(ReminderIngredientPreview.cupUnit(forAmount: "1 ½") == "cups")
    #expect(ReminderIngredientPreview.cupUnit(forAmount: "2") == "cups")
    #expect(ReminderIngredientPreview.cupUnit(forAmount: "0") == "cups")
    #expect(ReminderIngredientPreview.cupUnit(forAmount: "½–¾") == "cup")
    #expect(ReminderIngredientPreview.cupUnit(forAmount: "½–1") == "cup")
    #expect(ReminderIngredientPreview.cupUnit(forAmount: "½ - ¾") == "cup")
    #expect(ReminderIngredientPreview.cupUnit(forAmount: "½—1") == "cup")
    #expect(ReminderIngredientPreview.cupUnit(forAmount: "½ to 1") == "cup")
    #expect(ReminderIngredientPreview.cupUnit(forAmount: "0.25–0.75") == "cup")
    #expect(ReminderIngredientPreview.cupUnit(forAmount: "1–2") == "cups")
    #expect(ReminderIngredientPreview.cupUnit(forAmount: "1.5–2") == "cups")
    #expect(ReminderIngredientPreview.cupUnit(forAmount: "¾–1 ½") == "cups")
    #expect(ReminderIngredientPreview.cupUnit(forAmount: "½ to 2") == "cups")
    #expect(ReminderIngredientPreview.cupUnit(forAmount: "0.5–1.5") == "cups")
  }

  // MARK: - Container alt measures

  @Test func formatsContainerAltMeasuresWithUnitOrNilUnit() throws {
    let cansChickpeas = parsedIngredient("2 x 400g cans chickpeas")
    #expect(cansChickpeas.unit == .can)
    let chickpeasAsWritten = try #require(
      ReminderIngredientPreview(
        ingredient: cansChickpeas, recipeTitle: "Chana Masala", factor: 2, system: .asWritten)
    )
    #expect(chickpeasAsWritten.measure == "4 cans (400 g)")

    let chickpeasUS = try #require(
      ReminderIngredientPreview(
        ingredient: cansChickpeas, recipeTitle: "Chana Masala", factor: 2, system: .us)
    )
    #expect(chickpeasUS.measure == "4 cans (14 ⅛ oz)")

    let tinsTomatoes = parsedIngredient("2 (400g) tins tomatoes")
    #expect(tinsTomatoes.unit == nil)
    let tomatoesDoubled = try #require(
      ReminderIngredientPreview(
        ingredient: tinsTomatoes, recipeTitle: "Pasta", factor: 2, system: .asWritten)
    )
    #expect(tomatoesDoubled.measure == "4 (400 g)")

    let cartonsStock = makeIngredient(
      quantity: Quantity(min: 2, max: nil),
      unit: nil,
      item: "cartons stock",
      alt: AltMeasure(quantity: Quantity(min: 250, max: nil), unit: .ml)
    )
    let cartonsUS = try #require(
      ReminderIngredientPreview(
        ingredient: cartonsStock, recipeTitle: "Soup", factor: 1.5, system: .us)
    )
    #expect(cartonsUS.measure == "3 (1 cup)")
  }

  // MARK: - Dual-system alt measures

  @Test func formatsDualSystemAltAcrossAllSystems() throws {
    let flour = parsedIngredient("1 1/2 cups (190g) flour, sifted")
    #expect(flour.unit == .cup)
    #expect(flour.alt == AltMeasure(quantity: Quantity(min: 190, max: nil), unit: .g))

    let asWritten = try #require(
      ReminderIngredientPreview(
        ingredient: flour, recipeTitle: "Cake", factor: 2, system: .asWritten)
    )
    #expect(asWritten.measure == "3 cups (380 g)")

    let metric = try #require(
      ReminderIngredientPreview(
        ingredient: flour, recipeTitle: "Cake", factor: 2, system: .metric)
    )
    #expect(metric.measure == "380 g")

    let us = try #require(
      ReminderIngredientPreview(
        ingredient: flour, recipeTitle: "Cake", factor: 2, system: .us)
    )
    #expect(us.measure == "3 cups")

    let milk = parsedIngredient("250 ml (1 cup) milk")
    let milkUS = try #require(
      ReminderIngredientPreview(
        ingredient: milk, recipeTitle: "Custard", factor: 1, system: .us)
    )
    #expect(milkUS.measure == "1 cup")

    let milkAsWritten = try #require(
      ReminderIngredientPreview(
        ingredient: milk, recipeTitle: "Custard", factor: 1, system: .asWritten)
    )
    #expect(milkAsWritten.measure == "250 ml (1 cup)")

    let tomatoes = parsedIngredient("400g/14oz tin tomatoes")
    #expect(
      ReminderIngredientPreview(
        ingredient: tomatoes, recipeTitle: "Sauce", factor: 1, system: .metric)?.measure
        == "400 g"
    )
    #expect(
      ReminderIngredientPreview(
        ingredient: tomatoes, recipeTitle: "Sauce", factor: 1, system: .us)?.measure == "14 oz"
    )

    let butter = parsedIngredient("1/2 cup (1 stick) butter")
    #expect(
      ReminderIngredientPreview(
        ingredient: butter, recipeTitle: "Cookies", factor: 2, system: .asWritten)?.measure
        == "1 cup (2 sticks)"
    )
    #expect(
      ReminderIngredientPreview(
        ingredient: butter, recipeTitle: "Cookies", factor: 1, system: .metric)?.measure
        == "120 ml"
    )
  }

  // MARK: - Ranges, pinch, quantity-less, blanks, casing, notes

  @Test func formatsRangesPinchQuantityLessAndDropsEmptyLines() throws {
    let rangeCloves = makeIngredient(
      quantity: Quantity(min: 2, max: 3), unit: .clove, item: "garlic")
    #expect(
      ReminderIngredientPreview(
        ingredient: rangeCloves, recipeTitle: "Sauce", factor: 1, system: .asWritten)?.measure
        == "2–3 cloves"
    )

    let tinySalt = makeIngredient(quantity: Quantity(min: 1, max: nil), unit: .tsp, item: "salt")
    #expect(
      ReminderIngredientPreview(
        ingredient: tinySalt, recipeTitle: "Sauce", factor: 1.0 / 32, system: .asWritten)?.measure
        == "pinch"
    )

    let tinyDualSalt = makeIngredient(
      quantity: Quantity(min: 0.25, max: nil),
      unit: .tsp,
      item: "cayenne",
      alt: AltMeasure(quantity: Quantity(min: 1.25, max: nil), unit: .ml)
    )
    #expect(
      ReminderIngredientPreview(
        ingredient: tinyDualSalt, recipeTitle: "Sauce", factor: 0.1, system: .asWritten)?.measure
        == "pinch"
    )

    let quantityLess = makeIngredient(item: "fresh herbs", note: "to taste", optional: true)
    let herbPreview = try #require(
      ReminderIngredientPreview(
        ingredient: quantityLess, recipeTitle: "Soup", factor: 2, system: .metric)
    )
    #expect(herbPreview.measure == nil)
    #expect(herbPreview.itemText == "fresh herbs")
    #expect(herbPreview.note == "to taste")
    #expect(herbPreview.optional)
    #expect(herbPreview.draft == ReminderDraft(title: "Fresh herbs", notes: "to taste · Soup"))

    let blankBoth = makeIngredient(item: "   \n ", original: "\t ")
    #expect(
      ReminderIngredientPreview(
        ingredient: blankBoth, recipeTitle: "Soup", factor: 1, system: .asWritten) == nil
    )

    let fallbackOriginal = makeIngredient(item: "  ", original: "  Dijon mustard  ")
    let fallbackPreview = try #require(
      ReminderIngredientPreview(
        ingredient: fallbackOriginal, recipeTitle: "Dressing", factor: 1, system: .asWritten)
    )
    #expect(fallbackPreview.itemText == "Dijon mustard")
    #expect(fallbackPreview.draft.title == "Dijon mustard")
  }

  @Test func sentenceCasesFirstNonWhitespaceAndPreservesInternalCapitalsAndFormatsNotes() throws {
    let parmesan = makeIngredient(
      quantity: Quantity(min: 50, max: nil),
      unit: .g,
      item: "  freshly grated Parmesan  ",
      note: "  plus extra for serving  ",
      optional: true
    )
    let preview = try #require(
      ReminderIngredientPreview(
        ingredient: parmesan, recipeTitle: "  Pasta al Limone  ", factor: 1, system: .asWritten)
    )
    #expect(preview.itemText == "freshly grated Parmesan")
    #expect(preview.note == "plus extra for serving")
    #expect(preview.draft.title == "Freshly grated Parmesan")
    #expect(preview.draft.notes == "50 g · plus extra for serving · Pasta al Limone")

    let dijon = makeIngredient(item: "Dijon mustard")
    #expect(
      ReminderIngredientPreview(
        ingredient: dijon, recipeTitle: "Vinaigrette", factor: 1, system: .asWritten)?.draft.title
        == "Dijon mustard"
    )

    let leadingBlankNote = makeIngredient(
      quantity: Quantity(min: 1, max: nil),
      unit: .tbsp,
      item: "olive oil",
      note: "   "
    )
    let oilPreview = try #require(
      ReminderIngredientPreview(
        ingredient: leadingBlankNote, recipeTitle: "Salad", factor: 1, system: .asWritten)
    )
    #expect(oilPreview.note == nil)
    #expect(oilPreview.draft.notes == "1 tbsp · Salad")
  }

  // MARK: - Selection rules

  @Test func selectionInitializesDefaultsDropsBlanksPreservesSectionsAndToggleAll() {
    let ingredients = [
      makeIngredient(
        section: "For the cake", quantity: Quantity(min: 200, max: nil), unit: .g, item: "butter"),
      makeIngredient(section: "For the cake", item: "   ", original: "  "),
      makeIngredient(
        section: "For the cake", item: "vanilla extract", optional: true),
      makeIngredient(
        section: "For the glaze", quantity: Quantity(min: 200, max: nil), unit: .g, item: "butter"),
      makeIngredient(
        section: "For the glaze", quantity: Quantity(min: 250, max: nil), unit: .ml,
        item: "cream"),
    ]

    var selection = RemindersReviewSelection(
      ingredients: ingredients,
      recipeTitle: "Pound Cake",
      factor: 1,
      system: .asWritten,
      canRewriteIngredients: true
    )

    // Blank row dropped; 4 kept rows across 2 sections.
    #expect(selection.totalCount == 4)
    #expect(selection.selectedCount == 3)
    #expect(!selection.allSelected)
    #expect(selection.sections.map(\.heading) == ["For the cake", "For the glaze"])
    #expect(selection.sections[0].rows.count == 2)
    #expect(selection.sections[1].rows.count == 2)

    // Non-optional checked, optional unchecked.
    let optionalRow = selection.rows[1]
    #expect(optionalRow.optional)
    #expect(!selection.isSelected(rowID: optionalRow.id))
    #expect(selection.isSelected(rowID: selection.rows[0].id))

    // toggleAll selects all when < totalCount, then deselects all when == totalCount.
    selection.toggleAll()
    #expect(selection.selectedCount == 4)
    #expect(selection.allSelected)

    selection.toggleAll()
    #expect(selection.selectedCount == 0)
    #expect(!selection.allSelected)

    selection.selectAll()
    #expect(selection.selectedCount == 4)

    selection.deselectAll()
    #expect(selection.selectedCount == 0)

    // Re-select both "butter" rows across sections and verify 1:1 order without deduplication.
    selection.toggle(rowID: selection.rows[0].id)
    selection.toggle(rowID: selection.rows[2].id)
    selection.toggle(rowID: selection.rows[3].id)

    let usDrafts = selection.drafts(for: .us)
    #expect(usDrafts.count == 3)
    #expect(usDrafts.map(\.title) == ["Butter", "Butter", "Cream"])
    #expect(usDrafts[2].notes == "1 cup · Pound Cake")

    // Out-of-bounds toggle is a safe no-op.
    selection.toggle(rowID: 999)
    #expect(selection.selectedCount == 3)
  }

  @Test func selectionHandlesEmptyAndRepeatedHeadingsAndFallbackOriginalWithMeasure() throws {
    let emptySelection = RemindersReviewSelection(
      ingredients: [],
      recipeTitle: "Empty",
      factor: 1,
      system: .asWritten,
      canRewriteIngredients: false
    )
    #expect(emptySelection.totalCount == 0)
    #expect(emptySelection.selectedCount == 0)
    #expect(!emptySelection.allSelected)
    #expect(!emptySelection.canRewriteIngredients)
    #expect(emptySelection.drafts(for: .asWritten).isEmpty)

    let repeated = RemindersReviewSelection(
      ingredients: [
        makeIngredient(section: "Sauce", item: "tomatoes"),
        makeIngredient(section: "Pasta", item: "spaghetti"),
        makeIngredient(section: "Sauce", item: "basil"),
        makeIngredient(
          section: "EmptySection",
          item: "   ",
          original: "  "
        ),
        makeIngredient(
          quantity: Quantity(min: 1, max: nil),
          unit: .cup,
          item: "",
          original: "  cream  "
        ),
      ],
      recipeTitle: "Pasta",
      factor: 1,
      system: .asWritten,
      canRewriteIngredients: true
    )

    #expect(repeated.sections.map(\.heading) == ["Sauce", "Pasta", "Sauce", nil])
    let cream = repeated.preview(for: repeated.rows[3], system: .asWritten)
    #expect(cream.measure == "1 cup")
    #expect(cream.itemText == "cream")
    #expect(cream.draft == ReminderDraft(title: "Cream", notes: "1 cup · Pasta"))
  }

  @Test func hasSendableIngredientsRejectsEmptyAndBlankOnlyRecords() {
    #expect(!RemindersReviewSelection.hasSendableIngredients([]))
    #expect(
      !RemindersReviewSelection.hasSendableIngredients([
        makeIngredient(item: "   ", original: "\n\t "),
        makeIngredient(quantity: Quantity(min: 1, max: nil), unit: .cup, item: "", original: "  "),
      ])
    )
    #expect(
      RemindersReviewSelection.hasSendableIngredients([
        makeIngredient(item: "   ", original: "  "),
        makeIngredient(item: "  ", original: "sea salt"),
      ])
    )
    #expect(
      RemindersReviewSelection.hasSendableIngredients([
        makeIngredient(item: "flour")
      ])
    )
  }
}
