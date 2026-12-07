import Bedrock
import CauldronKit
import SwiftUI

/// Inline grouped list picker shown inside `RemindersReviewSheet` when no target list is resolved
/// yet (first-time setup or missing default/one-off list recovery).
struct RemindersInlineListPicker: View {
  let service: RemindersService
  let missingTitle: String?
  let isOneOffOverride: Bool
  let onSelect: (RemindersListSummary) -> Void

  private var promptText: CopyString {
    isOneOffOverride ? Copy.reminders.sheet.oneOffHint : Copy.reminders.sheet.chooseListPrompt
  }

  var body: some View {
    Form {
      if let missingTitle {
        Section {
          RemindersSheetNoticeBanner(kind: .missingList(missingTitle))
        }
        .brandFormRows()
      }

      if service.showsSourceHeaders {
        ForEach(service.groups.enumerated(), id: \.element.id) { index, group in
          Section {
            ForEach(group.lists) { list in
              RemindersInlineListRow(list: list) {
                onSelect(list)
              }
            }
          } header: {
            if index == 0, missingTitle == nil {
              VStack(alignment: .leading, spacing: Space.s2) {
                promptHeader
                sourceHeader(group.sourceTitle)
              }
            } else {
              sourceHeader(group.sourceTitle)
            }
          }
          .brandFormRows()
        }
      } else {
        Section {
          ForEach(service.writableLists) { list in
            RemindersInlineListRow(list: list) {
              onSelect(list)
            }
          }
        } header: {
          if missingTitle == nil {
            promptHeader
          }
        }
        .brandFormRows()
      }
    }
    .formStyle(.grouped)
    .brandSectionSpacing()
    .brandForm()
  }

  private var promptHeader: some View {
    Text(verbatim: promptText.text)
      .bedrockType(.callout)
      .foregroundStyle(Brand.Colors.textMuted)
      .textCase(nil)
      .fixedSize(horizontal: false, vertical: true)
  }

  private func sourceHeader(_ title: String) -> some View {
    Text(verbatim: title)
      .bedrockType(.caption)
  }
}

#if DEBUG
  #Preview("Light") {
    let store = InMemoryRemindersStore(
      authorization: .authorized,
      lists: [
        RemindersListSummary(
          id: "g1", title: "Groceries", sourceID: "icloud", sourceTitle: "iCloud",
          isDefaultSource: true, isWritable: true),
        RemindersListSummary(
          id: "w1", title: "Errands", sourceID: "work", sourceTitle: "Work",
          isDefaultSource: false, isWritable: true),
      ]
    )
    let service = RemindersService(store: store, preferences: InMemoryTargetListStore())
    RemindersInlineListPicker(
      service: service,
      missingTitle: "Weekly Shop",
      isOneOffOverride: false
    ) { _ in }
    .task { await service.refresh() }
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .light)
  }

  #Preview("Dark") {
    let store = InMemoryRemindersStore(
      authorization: .authorized,
      lists: [
        RemindersListSummary(
          id: "g1", title: "Groceries", sourceID: "icloud", sourceTitle: "iCloud",
          isDefaultSource: true, isWritable: true)
      ]
    )
    let service = RemindersService(store: store, preferences: InMemoryTargetListStore())
    RemindersInlineListPicker(
      service: service,
      missingTitle: nil,
      isOneOffOverride: false
    ) { _ in }
    .task { await service.refresh() }
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .dark)
  }
#endif
