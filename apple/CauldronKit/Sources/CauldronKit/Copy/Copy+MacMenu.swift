extension Copy {
  /// What the Mac's menu bar says that nothing else already does. These strings have no
  /// counterpart in the web copy, so the reference fixture leaves them out. A menu item is a
  /// control, so all of it is plain; the items that name a magic verb (Start cooking) reuse the
  /// strings of the buttons they mirror instead of having a copy here.
  public struct MacMenu: Sendable {
    public let newRecipe = plain("New Recipe")
    public let newWindow = plain("New Window")
    /// File > Import Recipe…, which opens Distill. The ellipsis is the Mac's mark for a command that
    /// asks for more before it acts.
    public let importRecipe = plain("Import Recipe…")
    public let findRecipes = plain("Find Recipes")
    public let openInNewWindow = plain("Open in New Window")
    /// Recipe > Add to Reminders…, which opens the Reminders ingredient review sheet.
    public let addToReminders = plain("Add to Reminders…")

    public init() {}
  }
}
