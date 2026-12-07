/// One item to add to an Apple Reminders list.
struct ReminderPayload: Sendable, Equatable {
  var title: String
  var notes: String
}
