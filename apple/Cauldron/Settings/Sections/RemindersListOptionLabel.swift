import Bedrock
import CauldronKit
import SwiftUI

/// A single Reminders list row in the Settings picker using pure Bedrock styling.
struct RemindersListOptionLabel: View {
  let list: RemindersListSummary

  var body: some View {
    Label {
      Text(verbatim: list.title)
        .bedrockType(.body)
    } icon: {
      Image(systemName: "list.bullet")
        .foregroundStyle(Brand.Colors.textMuted)
    }
  }
}
