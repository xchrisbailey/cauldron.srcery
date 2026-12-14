// Every string of packages/shared/src/copy.ts (the TypeScript reference), dumped once as the
// fixture the Swift copy module is compared against. Sign-in and account strings are left
// out. It is data: don't edit it by hand, and regenerate it only from the reference. (The week,
// Gather and tracker sections, the macro strings and the reworded tagline were edited out by
// hand when those screens left for another app, #285. A recipe's own macro strings came back by
// hand with their everyday and magic forms, with the recipe page's estimate mark, decision 40,
// and the Log in Macro Major action, #341.)

import CauldronKit

struct CopyReferenceString: Sendable {
  let path: String
  let tone: Tone
  let text: String
  var magic: String?
}

struct CopyReferenceCall: Sendable {
  let call: String
  let actual: CopyString
  let tone: Tone
  let text: String
  var magic: String?
}

enum CopyReference {
  /// Every string without arguments, by dotted path.
  static let strings: [CopyReferenceString] = [
    .init(path: "brewing.nextStep", tone: .plain, text: "Next step"),
    .init(path: "brewing.previousStep", tone: .plain, text: "Previous step"),
    .init(path: "brewing.leave", tone: .plain, text: "Back to the recipe"),
    .init(path: "brewing.forThisStep", tone: .plain, text: "For this step"),
    .init(path: "brewing.startTimer", tone: .plain, text: "Start timer"),
    .init(path: "brewing.pause", tone: .plain, text: "Pause"),
    .init(path: "brewing.resume", tone: .plain, text: "Resume"),
    .init(path: "brewing.reset", tone: .plain, text: "Reset"),
    .init(path: "brewing.timeUp", tone: .plain, text: "Time's up"),
    .init(path: "brewing.timers", tone: .plain, text: "Timers"),
    .init(path: "brewing.wakeOn", tone: .plain, text: "Screen stays on while you cook"),
    .init(
      path: "brewing.wakeOff", tone: .plain,
      text: "This browser can't keep the screen on, so it may sleep."),
    .init(
      path: "brewing.wakeRefused", tone: .plain,
      text: "The browser wouldn't keep the screen on just now, so it may sleep."),
    .init(
      path: "brewing.keys", tone: .plain,
      text: "Arrow keys move between steps. Space starts or pauses the timer."),
    .init(
      path: "brewing.noSteps", tone: .plain,
      text: "This recipe has no method steps yet. Add some, then start cooking."),
    .init(path: "brewing.editRecipe", tone: .plain, text: "Edit recipe"),
    .init(
      path: "brewing.brewed", tone: .voice,
      text: "Done cooking",
      magic: "Brewed"),
    .init(
      path: "brewing.couldntSave", tone: .plain,
      text: "Couldn't mark it cooked. Check your connection and try again."),
    .init(
      path: "editor.newTitle", tone: .voice,
      text: "New recipe",
      magic: "Conjure a recipe"),
    .init(path: "editor.editTitle", tone: .plain, text: "Edit recipe"),
    .init(path: "editor.save", tone: .plain, text: "Save recipe"),
    .init(path: "editor.done", tone: .plain, text: "Done"),
    .init(path: "editor.startOver", tone: .plain, text: "Start over"),
    .init(path: "editor.startOverConfirm", tone: .plain, text: "Clear this draft and start over?"),
    .init(path: "editor.draftKept", tone: .plain, text: "Draft kept on this device"),
    .init(
      path: "editor.couldntSave", tone: .plain,
      text: "Couldn't save. Check your connection and try again."),
    .init(path: "editor.leaveTitle", tone: .plain, text: "Leave without saving?"),
    .init(
      path: "editor.leaveBody", tone: .plain, text: "Your latest changes haven't been saved yet."),
    .init(path: "editor.leave", tone: .plain, text: "Leave"),
    .init(path: "editor.stay", tone: .plain, text: "Keep editing"),
    .init(path: "editor.title", tone: .plain, text: "Title"),
    .init(path: "editor.description", tone: .plain, text: "Description"),
    .init(path: "editor.servings", tone: .plain, text: "Serves"),
    .init(path: "editor.prepMinutes", tone: .plain, text: "Prep (min)"),
    .init(path: "editor.cookMinutes", tone: .plain, text: "Cook (min)"),
    .init(path: "editor.totalMinutes", tone: .plain, text: "Total (min)"),
    .init(path: "editor.macros", tone: .plain, text: "Per serving"),
    .init(
      path: "editor.macrosHint", tone: .voice,
      text: "Optional. Fill them in, or estimate them from the ingredients.",
      magic: "Optional. Fill them in, or divine them from the ingredients."),
    .init(
      path: "editor.divineMacros", tone: .voice, text: "Estimate macros", magic: "Divine macros"),
    .init(path: "editor.divining", tone: .voice, text: "Estimating…", magic: "Divining…"),
    .init(
      path: "editor.divined", tone: .voice,
      text: "Estimated from the ingredients. Check them before you save.",
      magic: "Divined from the ingredients. Check them before you save."),
    .init(path: "editor.divineNeedsIngredients", tone: .plain, text: "Add some ingredients first."),
    .init(
      path: "editor.divineUnavailable", tone: .plain,
      text: "Estimating needs an AI model, and none is set up."),
    .init(
      path: "editor.divineFailed", tone: .plain,
      text: "Couldn't estimate the macros. Try again, or fill them in yourself."),
    .init(path: "editor.macroFields.calories", tone: .plain, text: "Calories"),
    .init(path: "editor.macroFields.protein", tone: .plain, text: "Protein (g)"),
    .init(path: "editor.macroFields.carbs", tone: .plain, text: "Carbs (g)"),
    .init(path: "editor.macroFields.fat", tone: .plain, text: "Fat (g)"),
    .init(path: "editor.sourceUrl", tone: .plain, text: "Source link"),
    .init(path: "editor.tags", tone: .plain, text: "Tags"),
    .init(path: "editor.tagsHint", tone: .plain, text: "Press Enter or comma to add a tag."),
    .init(path: "editor.notes", tone: .plain, text: "Notes"),
    .init(path: "editor.ingredients", tone: .plain, text: "Ingredients"),
    .init(
      path: "editor.ingredientsHint", tone: .plain,
      text:
        "One ingredient per line, like \"1 1/2 cups flour, sifted\". Paste a whole list to split it. A line like \"For the sauce:\" starts a section."
    ),
    .init(path: "editor.addIngredient", tone: .plain, text: "Add ingredient"),
    .init(path: "editor.addHeading", tone: .plain, text: "Add section"),
    .init(path: "editor.steps", tone: .plain, text: "Method"),
    .init(
      path: "editor.stepsHint", tone: .plain,
      text:
        "Enter starts a new step and Shift+Enter a new line. Times like \"bake 25 minutes\" become timers."
    ),
    .init(path: "editor.addStep", tone: .plain, text: "Add step"),
    .init(path: "editor.remove", tone: .plain, text: "Remove"),
    .init(path: "editor.move", tone: .plain, text: "Move"),
    .init(
      path: "editor.moveHint", tone: .plain,
      text:
        "Drag, or press the arrow keys, to reorder. Alt plus an arrow key moves a row from its field."
    ),
    .init(path: "editor.fix", tone: .plain, text: "Fix"),
    .init(path: "editor.resetLine", tone: .plain, text: "Read it from the line again"),
    .init(path: "editor.quantity", tone: .plain, text: "Quantity"),
    .init(path: "editor.unit", tone: .plain, text: "Unit"),
    .init(path: "editor.noUnit", tone: .plain, text: "No unit"),
    .init(path: "editor.item", tone: .plain, text: "Ingredient"),
    .init(path: "editor.note", tone: .plain, text: "Note"),
    .init(path: "editor.optional", tone: .plain, text: "Optional"),
    .init(path: "editor.addTimer", tone: .plain, text: "Add timer"),
    .init(path: "editor.changeTimer", tone: .plain, text: "Change timer"),
    .init(path: "editor.timerMinutes", tone: .plain, text: "Timer (min)"),
    .init(path: "editor.clearTimer", tone: .plain, text: "Remove timer"),
    .init(path: "editor.needsALook", tone: .plain, text: "Check this"),
    .init(
      path: "editor.fixErrors", tone: .plain,
      text: "Some fields need a fix before this can be saved."),
    .init(
      path: "editor.badQuantity", tone: .plain,
      text: "Use a number, a fraction like 1 1/2, or a range like 2-3."),
    .init(path: "errors.forbidden", tone: .plain, text: "You don't have access to that."),
    .init(path: "errors.notFound", tone: .plain, text: "We couldn't find that."),
    .init(
      path: "errors.invalidRequest", tone: .plain,
      text: "Something in that request wasn't right. Check it and try again."),
    .init(
      path: "errors.tooManyRequests", tone: .plain,
      text: "That's a lot of requests at once. Wait a moment and try again."),
    .init(
      path: "errors.internal", tone: .plain,
      text: "Something went wrong on our side. Try again in a moment."),
    .init(
      path: "errors.unavailable", tone: .plain,
      text: "Cauldron can't reach its database right now. Try again in a moment."),
    .init(
      path: "errors.crossSite", tone: .plain,
      text: "That request came from another site, so we didn't run it."),
    .init(
      path: "imports.title", tone: .voice,
      text: "Import a recipe",
      magic: "Distill a recipe"),
    .init(
      path: "imports.distill", tone: .voice,
      text: "Import",
      magic: "Distill"),
    .init(
      path: "imports.distilling", tone: .voice,
      text: "Importing…",
      magic: "Distilling…"),
    .init(path: "imports.link", tone: .plain, text: "Link"),
    .init(path: "imports.linkPlaceholder", tone: .plain, text: "https://"),
    .init(
      path: "imports.linkHint", tone: .plain, text: "A recipe page, or an Instagram or TikTok post."
    ),
    .init(path: "imports.orPaste", tone: .plain, text: "Or paste the recipe"),
    .init(
      path: "imports.pasteHint", tone: .plain,
      text: "Paste it from anywhere: a notes app, an email, a caption."),
    .init(path: "imports.pastePlaceholder", tone: .plain, text: "Title, ingredients and method"),
    .init(path: "imports.stop", tone: .plain, text: "Stop"),
    .init(path: "imports.stopped", tone: .plain, text: "Stopped."),
    .init(
      path: "imports.another", tone: .voice,
      text: "Import another",
      magic: "Distill another"),
    .init(path: "imports.review", tone: .plain, text: "Check the highlighted fields, then save."),
    .init(path: "imports.unsureLine", tone: .plain, text: "we may have misread it"),
    .init(path: "imports.source", tone: .plain, text: "Source"),
    .init(path: "imports.pasted", tone: .plain, text: "Pasted text"),
    .init(path: "imports.openDuplicate", tone: .plain, text: "Open it"),
    .init(path: "imports.saveAnyway", tone: .plain, text: "Saving makes a second copy."),
    .init(path: "imports.pasteInstead", tone: .plain, text: "Paste the text instead"),
    .init(path: "imports.tryAgain", tone: .plain, text: "Try again"),
    .init(
      path: "imports.couldntStart", tone: .plain,
      text: "Couldn't start importing. Check your connection and try again."),
    .init(path: "imports.alreadySaved", tone: .plain, text: "That draft is already saved."),
    .init(path: "imports.notReady", tone: .plain, text: "That draft isn't ready to save."),
    .init(
      path: "imports.couldntRead", tone: .plain,
      text: "Couldn't read that page. Paste the recipe text instead."),
    .init(
      path: "imports.noRecipe", tone: .plain,
      text: "We couldn't find a recipe there. Paste the recipe text instead."),
    .init(
      path: "imports.noRecipeInText", tone: .plain,
      text: "We couldn't find a recipe in that text. Check it has the ingredients and the method."),
    .init(
      path: "imports.spokenOnly", tone: .plain,
      text:
        "That post's caption doesn't have the recipe. It may only be spoken in the video, so paste the recipe text instead."
    ),
    .init(
      path: "imports.tooLarge", tone: .plain,
      text: "That page is too large to read. Paste the recipe text instead."),
    .init(
      path: "imports.blocked", tone: .plain,
      text: "We can't open that link. Paste the recipe text instead."),
    .init(
      path: "imports.timeout", tone: .plain,
      text: "That took too long. Try again, or paste the recipe text instead."),
    .init(
      path: "imports.unavailable", tone: .plain,
      text:
        "Importing isn't available right now. Try again in a moment, or add the recipe by hand."
    ),
    .init(
      path: "imports.dailyLimit", tone: .plain,
      text:
        "That's a lot of importing for one day. Try again tomorrow, or add the recipe by hand."
    ),
    .init(path: "library.search", tone: .plain, text: "Search recipes"),
    .init(path: "library.searchPlaceholder", tone: .plain, text: "Name, ingredient or tag"),
    .init(path: "library.sort", tone: .plain, text: "Sort"),
    .init(path: "library.sortRecent", tone: .plain, text: "Newest"),
    .init(path: "library.sortTitle", tone: .plain, text: "A to Z"),
    .init(path: "library.sortLastCooked", tone: .plain, text: "Last cooked"),
    .init(path: "library.tag", tone: .plain, text: "Tag"),
    .init(path: "library.allTags", tone: .plain, text: "All tags"),
    .init(path: "library.view", tone: .plain, text: "View"),
    .init(path: "library.grid", tone: .plain, text: "Grid"),
    .init(path: "library.list", tone: .plain, text: "List"),
    .init(
      path: "library.noMatches", tone: .plain,
      text: "No recipes match that. Try another word, or clear the filters."),
    .init(path: "library.clearFilters", tone: .plain, text: "Clear filters"),
    .init(path: "library.loadingMore", tone: .plain, text: "Loading more recipes"),
    .init(path: "library.couldntLoadMore", tone: .plain, text: "Couldn't load more recipes."),
    .init(path: "library.retry", tone: .plain, text: "Try again"),
    .init(path: "library.results", tone: .plain, text: "Recipes"),
    .init(path: "library.actions", tone: .plain, text: "Jump to"),
    .init(path: "library.noResults", tone: .plain, text: "Nothing matches. Try another word."),
    .init(
      path: "library.summonHelp", tone: .plain,
      text: "Use the arrow keys to choose and Enter to open."),
    .init(path: "nav.recipes", tone: .plain, text: "Recipes"),
    .init(path: "pageTitles.recipe", tone: .plain, text: "Recipe"),
    .init(path: "pageTitles.brew", tone: .voice, text: "Cook mode", magic: "Brew"),
    .init(path: "photos.add", tone: .plain, text: "Add a photo"),
    .init(path: "photos.replace", tone: .plain, text: "Replace photo"),
    .init(path: "photos.remove", tone: .plain, text: "Remove photo"),
    .init(path: "photos.uploading", tone: .plain, text: "Uploading photo…"),
    .init(path: "photos.unsupported", tone: .plain, text: "Use a JPEG, PNG, WebP or AVIF photo."),
    .init(
      path: "photos.tooLarge", tone: .plain, text: "That photo is over 15 MB. Try a smaller one."),
    .init(
      path: "photos.tooBig", tone: .plain,
      text: "That photo is too large to process. Try a smaller one."),
    .init(
      path: "photos.couldntRead", tone: .plain,
      text: "We couldn't read that photo. Try another one."),
    .init(
      path: "photos.couldntFetch", tone: .plain, text: "We couldn't fetch a photo from that link."),
    .init(
      path: "photos.uploadExpired", tone: .plain,
      text: "That upload has expired. Choose the photo again."),
    .init(
      path: "photos.storageFull", tone: .plain,
      text:
        "Your photo storage is full. Take photos off recipes you no longer need; the space comes back within a day."
    ),
    .init(path: "quantities.pinch", tone: .plain, text: "pinch"),
    .init(path: "recipeView.ingredients", tone: .plain, text: "Ingredients"),
    .init(path: "recipeView.method", tone: .plain, text: "Method"),
    .init(path: "recipeView.fewer", tone: .plain, text: "Fewer servings"),
    .init(path: "recipeView.more", tone: .plain, text: "More servings"),
    .init(path: "recipeView.servingsFor", tone: .plain, text: "Servings"),
    .init(path: "recipeView.units", tone: .plain, text: "Units"),
    .init(path: "recipeView.asWritten", tone: .plain, text: "As written"),
    .init(path: "recipeView.metric", tone: .plain, text: "Metric"),
    .init(path: "recipeView.us", tone: .plain, text: "US"),
    .init(path: "recipeView.total", tone: .plain, text: "total"),
    .init(path: "recipeView.prep", tone: .plain, text: "prep"),
    .init(path: "recipeView.cook", tone: .plain, text: "cook"),
    .init(path: "recipeView.edit", tone: .plain, text: "Edit"),
    .init(path: "recipeView.duplicate", tone: .plain, text: "Duplicate"),
    .init(path: "recipeView.duplicated", tone: .plain, text: "Copy made. You're editing it now."),
    .init(path: "recipeView.print", tone: .plain, text: "Print"),
    .init(path: "recipeView.moreActions", tone: .plain, text: "More actions"),
    .init(
      path: "recipeView.markBrewed", tone: .voice,
      text: "Cooked it today",
      magic: "Brewed it today"),
    .init(
      path: "recipeView.brewedToday", tone: .voice,
      text: "Marked as cooked today.",
      magic: "Brewed. Marked as cooked today."),
    .init(path: "recipeView.optional", tone: .plain, text: "optional"),
    .init(path: "recipeView.undo", tone: .plain, text: "Undo"),
    .init(path: "recipeView.restored", tone: .plain, text: "Restored."),
    .init(path: "recipeView.cancel", tone: .plain, text: "Cancel"),
    .init(
      path: "recipeView.notFound", tone: .plain,
      text: "We couldn't find that recipe. It may have been deleted."),
    .init(path: "recipeView.backToRecipes", tone: .plain, text: "Back to recipes"),
    .init(path: "recipeView.macrosEstimated", tone: .plain, text: "estimate"),
    .init(path: "recipeView.logInMacroMajor", tone: .plain, text: "Log in Macro Major"),
    .init(
      path: "recipes.conjure", tone: .voice,
      text: "New recipe",
      magic: "Conjure a recipe"),
    .init(
      path: "recipes.distillFromLink", tone: .voice,
      text: "Import from a link",
      magic: "Distill from a link"),
    .init(
      path: "recipes.distill", tone: .voice,
      text: "Import",
      magic: "Distill"),
    .init(
      path: "recipes.summon", tone: .voice,
      text: "Find a recipe",
      magic: "Summon a recipe"),
    .init(
      path: "recipes.startBrewing", tone: .voice,
      text: "Start cooking",
      magic: "Start brewing"),
    .init(
      path: "recipes.brewed", tone: .voice,
      text: "Done cooking",
      magic: "Brewed"),
    .init(
      path: "recipes.saving", tone: .voice,
      text: "Saving…",
      magic: "Simmering…"),
    .init(
      path: "recipes.saved", tone: .voice,
      text: "Saved",
      magic: "Set"),
    .init(
      path: "recipes.empty", tone: .voice,
      text: "No recipes yet. Add one, or import it from a link.",
      magic: "No recipes yet. Conjure one, or distill it from a link."),
    .init(
      path: "recipes.tagNameTaken", tone: .plain, text: "You already have a tag with that name."),
    .init(
      path: "recipes.summonHint", tone: .plain, text: "Search by recipe name, ingredient or tag."),
    .init(path: "ui.appName", tone: .plain, text: "Cauldron"),
    .init(path: "ui.byline", tone: .plain, text: "by srcery"),
    .init(
      path: "ui.footer", tone: .voice,
      text: "Cauldron, made at srcery.computer",
      magic: "Cauldron, stirred at srcery.computer"),
    .init(path: "ui.wordmark", tone: .plain, text: "cauldron"),
    .init(
      path: "ui.tagline", tone: .voice,
      text: "A recipe box. Add recipes, import them from a link, and cook them step by step.",
      magic: "A recipe box. Conjure recipes, distill them from a link, and brew them step by step."
    ),
    .init(path: "ui.menu", tone: .plain, text: "Menu"),
    .init(path: "ui.close", tone: .plain, text: "Close"),
    .init(path: "ui.loading", tone: .plain, text: "Loading"),
    .init(path: "ui.tryAgain", tone: .plain, text: "Try again"),
    .init(path: "ui.skipToContent", tone: .plain, text: "Skip to content"),
    .init(path: "ui.mainNav", tone: .plain, text: "Main"),
    .init(path: "ui.goHome", tone: .plain, text: "Back to Cauldron"),
    .init(path: "ui.switchToLight", tone: .plain, text: "Switch to light theme"),
    .init(path: "ui.switchToDark", tone: .plain, text: "Switch to dark theme"),
    .init(path: "validation.required", tone: .plain, text: "Fill this in."),
    .init(path: "validation.link", tone: .plain, text: "Enter a link starting with https://"),
    .init(path: "validation.date", tone: .plain, text: "Use a real date, like 2026-10-01."),
    .init(
      path: "validation.quantity", tone: .plain, text: "Use an amount from 0 up to 99,999,999."),
    .init(
      path: "validation.range", tone: .plain,
      text: "The second amount in a range can't be smaller than the first."),
  ]

  /// Every string that takes arguments, called with samples that reach each branch.
  static let calls: [CopyReferenceCall] = [
    .init(
      call: "Copy.brewing.stepOf(2, 5)", actual: Copy.brewing.stepOf(2, 5), tone: .plain,
      text: "2 of 5"),
    .init(
      call: "Copy.brewing.timerFor(3)", actual: Copy.brewing.timerFor(3), tone: .plain,
      text: "Step 3"),
    .init(
      call: "Copy.brewing.timerDone(\"Dal\", 3)", actual: Copy.brewing.timerDone("Dal", 3),
      tone: .plain, text: "Dal: the step 3 timer is done."),
    .init(
      call: "Copy.editor.removeTag(\"vegan\")", actual: Copy.editor.removeTag("vegan"),
      tone: .plain, text: "Remove tag vegan"),
    .init(
      call: "Copy.editor.ingredientLine(3)", actual: Copy.editor.ingredientLine(3), tone: .plain,
      text: "Ingredient 3"),
    .init(
      call: "Copy.editor.heading(2)", actual: Copy.editor.heading(2), tone: .plain,
      text: "Section heading 2"),
    .init(call: "Copy.editor.step(4)", actual: Copy.editor.step(4), tone: .plain, text: "Step 4"),
    .init(
      call: "Copy.editor.moved(2, 5)", actual: Copy.editor.moved(2, 5), tone: .plain,
      text: "Moved to position 2 of 5."),
    .init(
      call: "Copy.editor.fixLine(\"1 cup milk\")", actual: Copy.editor.fixLine("1 cup milk"),
      tone: .plain, text: "Fix how \"1 cup milk\" was read"),
    .init(
      call: "Copy.imports.duplicate(\"Dal\")", actual: Copy.imports.duplicate("Dal"), tone: .plain,
      text: "You already have a recipe from this link: Dal."),
    .init(
      call: "Copy.library.tagOption(\"Indian\", 3)", actual: Copy.library.tagOption("Indian", 3),
      tone: .plain, text: "Indian (3)"),
    .init(
      call: "Copy.library.count(0)", actual: Copy.library.count(0), tone: .plain, text: "0 recipes"),
    .init(
      call: "Copy.library.count(1)", actual: Copy.library.count(1), tone: .plain, text: "1 recipe"),
    .init(
      call: "Copy.library.count(12)", actual: Copy.library.count(12), tone: .plain,
      text: "12 recipes"),
    .init(
      call: "Copy.library.macroLine.calories(\"520\")",
      actual: Copy.library.macroLine.calories("520"), tone: .plain, text: "520 kcal"),
    .init(
      call: "Copy.library.macroLine.protein(\"31\")", actual: Copy.library.macroLine.protein("31"),
      tone: .plain, text: "31P"),
    .init(
      call: "Copy.library.macroLine.fat(\"12\")", actual: Copy.library.macroLine.fat("12"),
      tone: .plain, text: "12F"),
    .init(
      call: "Copy.library.macroLine.carbs(\"60\")", actual: Copy.library.macroLine.carbs("60"),
      tone: .plain, text: "60C"),
    .init(
      call: "Copy.library.macroLine.spoken.calories(\"520\")",
      actual: Copy.library.macroLine.spoken.calories("520"), tone: .plain, text: "520 kcal"),
    .init(
      call: "Copy.library.macroLine.spoken.protein(\"31\")",
      actual: Copy.library.macroLine.spoken.protein("31"), tone: .plain, text: "31 g protein"),
    .init(
      call: "Copy.library.macroLine.spoken.fat(\"12\")",
      actual: Copy.library.macroLine.spoken.fat("12"), tone: .plain, text: "12 g fat"),
    .init(
      call: "Copy.library.macroLine.spoken.carbs(\"60\")",
      actual: Copy.library.macroLine.spoken.carbs("60"), tone: .plain, text: "60 g carbs"),
    .init(
      call: "Copy.library.macroLine.spoken.label(\"520 kcal, 31 g protein\")",
      actual: Copy.library.macroLine.spoken.label("520 kcal, 31 g protein"), tone: .plain,
      text: "Per serving: 520 kcal, 31 g protein"),
    .init(
      call: "Copy.photos.alt(\"Dal\")", actual: Copy.photos.alt("Dal"), tone: .plain,
      text: "Photo of Dal"),
    .init(
      call: "Copy.recipeView.checked(2, 7)", actual: Copy.recipeView.checked(2, 7), tone: .plain,
      text: "2 of 7"),
    .init(
      call: "Copy.recipeView.serves(4)", actual: Copy.recipeView.serves(4), tone: .plain,
      text: "serves 4"),
    .init(
      call: "Copy.recipeView.scale(\"1.5\")", actual: Copy.recipeView.scale("1.5"), tone: .plain,
      text: "×1.5"),
    .init(
      call: "Copy.recipeView.from(\"Example Kitchen\")",
      actual: Copy.recipeView.from("Example Kitchen"), tone: .plain, text: "From Example Kitchen"),
    .init(
      call: "Copy.recipeView.by(\"Sam\")", actual: Copy.recipeView.by("Sam"), tone: .plain,
      text: "by Sam"),
    .init(
      call: "Copy.recipeView.lastCooked(\"2026-10-01\")",
      actual: Copy.recipeView.lastCooked("2026-10-01"), tone: .plain, text: "Last cooked 2026-10-01"
    ),
    .init(
      call: "Copy.recipeView.banished(\"Dal\")", actual: Copy.recipeView.banished("Dal"),
      tone: .voice, text: "Deleted Dal.", magic: "Banished Dal."),
    .init(
      call: "Copy.recipes.banishConfirm(\"Dal\").verb",
      actual: Copy.recipes.banishConfirm("Dal").verb, tone: .voice, text: "Delete", magic: "Banish"),
    .init(
      call: "Copy.recipes.banishConfirm(\"Dal\").confirm",
      actual: Copy.recipes.banishConfirm("Dal").confirm, tone: .plain,
      text: "Delete Dal? You can undo it straight after."),
    .init(
      call: "Copy.recipes.copyOf(\"Dal\")", actual: Copy.recipes.copyOf("Dal"), tone: .plain,
      text: "Dal (copy)"),
    .init(
      call: "Copy.validation.tooLong(200)", actual: Copy.validation.tooLong(200), tone: .plain,
      text: "Keep it to 200 characters or fewer."),
    .init(
      call: "Copy.validation.tooMany(30)", actual: Copy.validation.tooMany(30), tone: .plain,
      text: "Use 30 or fewer."),
    .init(
      call: "Copy.validation.wholeNumber(1, 1000)", actual: Copy.validation.wholeNumber(1, 1000),
      tone: .plain, text: "Use a whole number from 1 to 1000."),
    .init(
      call: "Copy.validation.numberBetween(0, 2000)",
      actual: Copy.validation.numberBetween(0, 2000), tone: .plain,
      text: "Use a number from 0 to 2000."),
  ]
}
