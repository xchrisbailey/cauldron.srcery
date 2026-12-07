/// Writable Reminders lists grouped by account (`sourceID`).
public struct RemindersListGroup: Sendable, Hashable, Identifiable {
  public var id: String
  public var sourceTitle: String
  public var lists: [RemindersListSummary]

  public init(id: String, sourceTitle: String, lists: [RemindersListSummary]) {
    self.id = id
    self.sourceTitle = sourceTitle
    self.lists = lists
  }
}

extension Collection where Element == RemindersListGroup {
  public var showsSourceHeaders: Bool {
    count > 1
  }
}
