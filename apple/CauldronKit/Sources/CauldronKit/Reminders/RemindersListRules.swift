import Foundation

/// Pure filtering, grouping, ordering, and resolution rules for Reminders lists.
public enum RemindersListRules {
  public static func writableLists(from lists: [RemindersListSummary]) -> [RemindersListSummary] {
    groups(from: lists).flatMap(\.lists)
  }

  public static func groups(from lists: [RemindersListSummary]) -> [RemindersListGroup] {
    let writable = lists.filter(\.isWritable)
    let bySource = Dictionary(grouping: writable, by: \.sourceID)
    return bySource.map { sourceID, items in
      let sortedItems = items.sorted(by: compareLists)
      let sourceTitle = sortedItems.first?.sourceTitle ?? ""
      return RemindersListGroup(
        id: sourceID,
        sourceTitle: sourceTitle,
        lists: sortedItems
      )
    }
    .sorted { lhs, rhs in
      let lhsDefault = lhs.lists.contains(where: \.isDefaultSource)
      let rhsDefault = rhs.lists.contains(where: \.isDefaultSource)
      if lhsDefault != rhsDefault {
        return lhsDefault
      }
      let titleOrder = lhs.sourceTitle.localizedStandardCompare(rhs.sourceTitle)
      if titleOrder != .orderedSame {
        return titleOrder == .orderedAscending
      }
      return lhs.id < rhs.id
    }
  }

  public static func showsSourceHeaders(for groups: [RemindersListGroup]) -> Bool {
    groups.showsSourceHeaders
  }

  public static func resolve(
    _ saved: RemindersTargetList?,
    against lists: [RemindersListSummary]
  ) -> RemindersListResolution {
    guard let saved else { return .unset }
    let writable = lists.filter(\.isWritable)
    if let match = writable.first(where: { $0.id == saved.calendarIdentifier }) {
      let updatedTarget: RemindersTargetList? =
        (match.title != saved.title || match.sourceTitle != saved.sourceTitle)
        ? RemindersTargetList(match)
        : nil
      return .resolved(match, updatedTarget: updatedTarget)
    }
    let nameMatches = writable.filter {
      $0.title == saved.title && $0.sourceTitle == saved.sourceTitle
    }
    if nameMatches.count == 1, let healed = nameMatches.first {
      return .resolved(healed, updatedTarget: RemindersTargetList(healed))
    }
    return .missing(fallbackTitle: saved.title)
  }

  private static func compareLists(
    _ lhs: RemindersListSummary,
    _ rhs: RemindersListSummary
  ) -> Bool {
    let titleOrder = lhs.title.localizedStandardCompare(rhs.title)
    if titleOrder != .orderedSame {
      return titleOrder == .orderedAscending
    }
    return lhs.id < rhs.id
  }
}
