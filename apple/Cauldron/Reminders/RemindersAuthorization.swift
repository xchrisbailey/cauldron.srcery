/// How the device's Reminders permission stands without leaking EventKit outside `LiveRemindersStore`.
enum RemindersAuthorization: Sendable, Equatable {
  case notDetermined
  case authorized
  case denied
  case restricted
}
