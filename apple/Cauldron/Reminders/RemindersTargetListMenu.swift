import Bedrock
import CauldronKit
import SwiftUI

/// Tappable target list pill with a one-off picker menu ("For this send only") grouped by source
/// when multiple accounts exist.
struct RemindersTargetListMenu: View {
  let service: RemindersService
  let activeList: RemindersListSummary?
  let isDisabled: Bool
  let singleLine: Bool
  let onSelect: (_ listID: String, _ title: String) -> Void

  private var displayTitle: String {
    activeList?.title ?? Copy.reminders.settings.noneOption.text
  }

  private var canChooseList: Bool {
    service.authorization == .authorized && !service.writableLists.isEmpty
  }

  @State private var showingPicker = false

  var body: some View {
    Group {
      if canChooseList {
        Button {
          showingPicker = true
        } label: {
          pillLabel(interactive: true)
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .popover(isPresented: $showingPicker, arrowEdge: .top) {
          RemindersTargetListPopover(
            service: service,
            activeList: activeList
          ) { listID, title in
            onSelect(listID, title)
            showingPicker = false
          }
        }
      } else {
        pillLabel(interactive: false)
          .accessibilityElement(children: .ignore)
      }
    }
    .accessibilityLabel(Text(verbatim: Copy.reminders.sheet.listAccessibilityLabel.text))
    .accessibilityValue(Text(verbatim: displayTitle))
  }

  private func pillLabel(interactive: Bool) -> some View {
    HStack(spacing: Space.s2) {
      Image(systemName: "list.bullet")
        .foregroundStyle(Brand.Colors.textMuted)
        .accessibilityHidden(true)
      Text(verbatim: displayTitle)
        .bedrockType(.callout)
        .lineLimit(singleLine ? 1 : nil)
        .multilineTextAlignment(.leading)
      if interactive {
        Image(systemName: "chevron.down")
          .bedrockType(.caption)
          .foregroundStyle(Brand.Colors.textMuted)
          .accessibilityHidden(true)
      }
    }
    .foregroundStyle(interactive ? Brand.Colors.text : Brand.Colors.textMuted)
    .padding(.horizontal, Space.s3)
    .padding(.vertical, Space.s1)
    .frame(minHeight: 32)
    .background(Brand.Colors.bgSurface, in: Capsule())
    .overlay {
      Capsule().stroke(Brand.Colors.borderStrong, lineWidth: 1)
    }
    .opacity(isDisabled ? 0.4 : 1)
    .frame(minWidth: 44, minHeight: 44)
    .contentShape(.rect)
  }
}
