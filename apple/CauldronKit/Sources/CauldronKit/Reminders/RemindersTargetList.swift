/// The chosen Reminders list stored per device, pairing EventKit's identifier with cached
/// titles so a re-sync can heal a replaced identifier or explain a deleted list.
public struct RemindersTargetList: Codable, Hashable, Sendable {
  public var calendarIdentifier: String
  public var title: String
  public var sourceTitle: String

  public init(calendarIdentifier: String, title: String, sourceTitle: String) {
    self.calendarIdentifier = calendarIdentifier
    self.title = title
    self.sourceTitle = sourceTitle
  }

  public init(_ summary: RemindersListSummary) {
    self.init(
      calendarIdentifier: summary.id,
      title: summary.title,
      sourceTitle: summary.sourceTitle
    )
  }
}
