import CauldronKit
import Foundation
import Testing

@Suite("Reminders list rules")
struct RemindersListRulesTests {
  private func list(
    id: String,
    title: String,
    sourceID: String = "icloud",
    sourceTitle: String = "iCloud",
    isDefaultSource: Bool = true,
    isWritable: Bool = true
  ) -> RemindersListSummary {
    RemindersListSummary(
      id: id,
      title: title,
      sourceID: sourceID,
      sourceTitle: sourceTitle,
      isDefaultSource: isDefaultSource,
      isWritable: isWritable
    )
  }

  @Test func filtersToWritableListsAndHidesHeadersForOneSource() {
    let lists = [
      list(
        id: "ro", title: "Holidays", sourceID: "sub", sourceTitle: "Subscribed",
        isDefaultSource: false, isWritable: false),
      list(id: "b", title: "List 10"),
      list(id: "a", title: "List 2"),
      list(id: "c", title: "Groceries"),
    ]

    let groups = RemindersListRules.groups(from: lists)
    #expect(groups.count == 1)
    #expect(!groups.showsSourceHeaders)
    #expect(!RemindersListRules.showsSourceHeaders(for: groups))
    #expect(groups.first?.id == "icloud")
    #expect(groups.first?.lists.map(\.id) == ["c", "a", "b"])
    #expect(RemindersListRules.writableLists(from: lists).map(\.id) == ["c", "a", "b"])
  }

  @Test func keepsSameNamedAccountsSeparateBySourceIDAndPutsDefaultFirst() {
    let lists = [
      list(
        id: "w2-a", title: "Beta", sourceID: "source-b", sourceTitle: "Work", isDefaultSource: false
      ),
      list(
        id: "alpha", title: "Home", sourceID: "source-alpha", sourceTitle: "Alpha",
        isDefaultSource: false),
      list(
        id: "w1-a", title: "Alpha", sourceID: "source-a", sourceTitle: "Work",
        isDefaultSource: false),
      list(
        id: "ic-2", title: "Reminders", sourceID: "source-ic", sourceTitle: "iCloud",
        isDefaultSource: true),
      list(
        id: "ic-1", title: "Groceries", sourceID: "source-ic", sourceTitle: "iCloud",
        isDefaultSource: true),
    ]

    let groups = RemindersListRules.groups(from: lists)
    #expect(groups.showsSourceHeaders)
    #expect(groups.map(\.id) == ["source-ic", "source-alpha", "source-a", "source-b"])
    #expect(groups[0].lists.map(\.title) == ["Groceries", "Reminders"])
    #expect(
      RemindersListRules.writableLists(from: lists).map(\.id) == [
        "ic-1", "ic-2", "alpha", "w1-a", "w2-a",
      ])
  }

  @Test func breaksEqualListTitleTiesByID() {
    let lists = [
      list(id: "id-z", title: "Groceries"),
      list(id: "id-a", title: "Groceries"),
    ]

    let sorted = RemindersListRules.writableLists(from: lists)
    #expect(sorted.map(\.id) == ["id-a", "id-z"])
  }

  @Test func resolvesNilAsUnsetAndExactMatchWithoutUpdate() {
    let groceries = list(id: "g1", title: "Groceries", sourceID: "ic", sourceTitle: "iCloud")
    #expect(RemindersListRules.resolve(nil, against: [groceries]) == .unset)

    let saved = RemindersTargetList(groceries)
    #expect(
      RemindersListRules.resolve(saved, against: [groceries])
        == .resolved(groceries, updatedTarget: nil)
    )
  }

  @Test func resolvesByIDFirstAndSyncsRenamedListOrSourceTitle() {
    let renamedList = list(id: "g1", title: "Market", sourceID: "ic", sourceTitle: "iCloud")
    let duplicateName = list(id: "g2", title: "Groceries", sourceID: "ic", sourceTitle: "iCloud")
    let saved = RemindersTargetList(
      calendarIdentifier: "g1",
      title: "Groceries",
      sourceTitle: "iCloud"
    )

    #expect(
      RemindersListRules.resolve(saved, against: [duplicateName, renamedList])
        == .resolved(
          renamedList,
          updatedTarget: RemindersTargetList(
            calendarIdentifier: "g1",
            title: "Market",
            sourceTitle: "iCloud"
          )
        )
    )

    let renamedSource = list(id: "g1", title: "Groceries", sourceID: "ic", sourceTitle: "Personal")
    #expect(
      RemindersListRules.resolve(saved, against: [renamedSource])
        == .resolved(
          renamedSource,
          updatedTarget: RemindersTargetList(
            calendarIdentifier: "g1",
            title: "Groceries",
            sourceTitle: "Personal"
          )
        )
    )
  }

  @Test func healsReplacedIDWhenSingleWritableTitleAndSourceTitleMatchExists() {
    let healed = list(id: "g-new", title: "Groceries", sourceID: "ic", sourceTitle: "iCloud")
    let wrongSource = list(
      id: "g-other",
      title: "Groceries",
      sourceID: "local",
      sourceTitle: "On My Mac",
      isDefaultSource: false
    )
    let readOnlySameName = list(
      id: "g-ro",
      title: "Groceries",
      sourceID: "ic",
      sourceTitle: "iCloud",
      isWritable: false
    )
    let saved = RemindersTargetList(
      calendarIdentifier: "g-old",
      title: "Groceries",
      sourceTitle: "iCloud"
    )

    #expect(
      RemindersListRules.resolve(saved, against: [wrongSource, readOnlySameName, healed])
        == .resolved(healed, updatedTarget: RemindersTargetList(healed))
    )
  }

  @Test func marksMissingWhenIDNotFoundAndMatchIsAbsentReadOnlyOrAmbiguous() {
    let saved = RemindersTargetList(
      calendarIdentifier: "g-old",
      title: "Groceries",
      sourceTitle: "Work"
    )

    // No match at all
    #expect(RemindersListRules.resolve(saved, against: []) == .missing(fallbackTitle: "Groceries"))

    // Saved ID became read-only
    let readOnly = list(
      id: "g-old",
      title: "Groceries",
      sourceID: "w1",
      sourceTitle: "Work",
      isWritable: false
    )
    #expect(
      RemindersListRules.resolve(saved, against: [readOnly]) == .missing(fallbackTitle: "Groceries")
    )

    // Two accounts with same display title both contain a "Groceries" list
    let first = list(
      id: "w1-g", title: "Groceries", sourceID: "w1", sourceTitle: "Work", isDefaultSource: false)
    let second = list(
      id: "w2-g", title: "Groceries", sourceID: "w2", sourceTitle: "Work", isDefaultSource: false)
    #expect(
      RemindersListRules.resolve(saved, against: [first, second])
        == .missing(fallbackTitle: "Groceries")
    )
  }

  @Test func targetListRoundTripsAsJSON() throws {
    let target = RemindersTargetList(
      calendarIdentifier: "cal-123",
      title: "Groceries",
      sourceTitle: "iCloud"
    )
    let data = try JSONEncoder().encode(target)
    let decoded = try JSONDecoder().decode(RemindersTargetList.self, from: data)
    #expect(decoded == target)
  }
}
