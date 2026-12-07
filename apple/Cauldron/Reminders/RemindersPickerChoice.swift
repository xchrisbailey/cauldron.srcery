/// Tag enum backing the Settings Reminders list picker so picking None from a missing list always
/// fires a state change.
enum RemindersPickerChoice: Hashable, Sendable {
  case none
  case missing
  case list(String)
}
