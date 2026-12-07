import Bedrock
import CauldronKit
import SwiftUI

/// Pure Bedrock row inside the inline Reminders list picker.
struct RemindersInlineListRow: View {
  let list: RemindersListSummary
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: Space.s2) {
        Image(systemName: "list.bullet")
          .foregroundStyle(Brand.Colors.textMuted)
          .accessibilityHidden(true)
        Text(verbatim: list.title)
          .bedrockType(.body)
          .foregroundStyle(Brand.Colors.text)
          .multilineTextAlignment(.leading)
        Spacer(minLength: Space.s2)
      }
      .frame(minHeight: 44)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
  }
}
