/// A contiguous run of Reminders review rows under an optional ingredient section heading.
public struct RemindersReviewSection: Sendable, Hashable, Identifiable {
  public let id: Int
  public let heading: String?
  public let rows: [RemindersReviewRow]

  public init(id: Int, heading: String?, rows: [RemindersReviewRow]) {
    self.id = id
    self.heading = heading
    self.rows = rows
  }
}
