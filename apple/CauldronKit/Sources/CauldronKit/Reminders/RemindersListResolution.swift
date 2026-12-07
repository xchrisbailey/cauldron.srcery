/// How a saved target list resolves against the writable lists currently in Reminders.
public enum RemindersListResolution: Equatable, Sendable {
  case unset
  case resolved(RemindersListSummary, updatedTarget: RemindersTargetList?)
  case missing(fallbackTitle: String)
}
