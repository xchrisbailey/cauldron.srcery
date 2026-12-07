/// One item prepared for delivery to Apple Reminders.
public struct ReminderDraft: Sendable, Hashable {
  public var title: String
  public var notes: String

  public init(title: String, notes: String) {
    self.title = title
    self.notes = notes
  }
}
