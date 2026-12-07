/// One Reminders list surfaced from EventKit as a plain `Sendable` snapshot.
public struct RemindersListSummary: Sendable, Hashable, Identifiable {
  public var id: String
  public var title: String
  public var sourceID: String
  public var sourceTitle: String
  public var isDefaultSource: Bool
  public var isWritable: Bool

  public init(
    id: String,
    title: String,
    sourceID: String,
    sourceTitle: String,
    isDefaultSource: Bool,
    isWritable: Bool
  ) {
    self.id = id
    self.title = title
    self.sourceID = sourceID
    self.sourceTitle = sourceTitle
    self.isDefaultSource = isDefaultSource
    self.isWritable = isWritable
  }
}
