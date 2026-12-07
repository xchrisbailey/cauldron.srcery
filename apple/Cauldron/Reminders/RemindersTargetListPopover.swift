import Bedrock
import CauldronKit
import SwiftUI

/// Popover picker listing writable Reminders lists for one-off target selection.
struct RemindersTargetListPopover: View {
  let service: RemindersService
  let activeList: RemindersListSummary?
  let onSelect: (_ listID: String, _ title: String) -> Void

  var body: some View {
    ViewThatFits(in: .vertical) {
      content
      ScrollView {
        content
      }
      .frame(maxHeight: 360)
    }
    .frame(minWidth: 220, maxWidth: 340, alignment: .leading)
    .presentationCompactAdaptation(.popover)
  }

  private var content: some View {
    VStack(alignment: .leading, spacing: Space.s2) {
      Text(verbatim: Copy.reminders.sheet.oneOffHint.text)
        .bedrockType(.caption)
        .foregroundStyle(Brand.Colors.textMuted)
        .padding(.horizontal, Space.s2)
        .accessibilityAddTraits(.isHeader)

      if service.showsSourceHeaders {
        ForEach(service.groups) { group in
          VStack(alignment: .leading, spacing: Space.s1) {
            Text(verbatim: group.sourceTitle)
              .bedrockType(.caption)
              .foregroundStyle(Brand.Colors.textMuted)
              .padding(.horizontal, Space.s2)
              .padding(.top, Space.s1)
              .accessibilityAddTraits(.isHeader)
            listRows(for: group.lists)
          }
        }
      } else {
        listRows(for: service.writableLists)
      }
    }
    .padding(Space.s3)
  }

  private func listRows(for lists: [RemindersListSummary]) -> some View {
    ForEach(lists) { list in
      Button {
        onSelect(list.id, list.title)
      } label: {
        HStack(spacing: Space.s2) {
          Image(systemName: "list.bullet")
            .foregroundStyle(Brand.Colors.textMuted)
            .accessibilityHidden(true)
          Text(verbatim: list.title)
            .bedrockType(.body)
            .foregroundStyle(Brand.Colors.text)
            .multilineTextAlignment(.leading)
          Spacer(minLength: Space.s2)
          if list.id == activeList?.id {
            Image(systemName: "checkmark")
              .foregroundStyle(Brand.Colors.primaryText)
              .accessibilityHidden(true)
          }
        }
        .padding(.horizontal, Space.s2)
        .frame(minHeight: 44)
        .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .accessibilityAddTraits(list.id == activeList?.id ? .isSelected : [])
    }
  }
}
