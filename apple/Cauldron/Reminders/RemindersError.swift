/// Errors surfaced when reading Reminders permission or writing items.
enum RemindersError: Error, Sendable, Equatable {
  case accessDenied
  case listUnavailable
  case saveFailed
}
