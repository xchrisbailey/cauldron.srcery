import Bedrock
import CauldronKit
import SwiftUI

/// Partial-read or missing-list informational notice shown inside the Reminders review sheet.
struct RemindersSheetNoticeBanner: View {
  enum Kind: Equatable {
    case partialRead
    case missingList(String)
  }

  let kind: Kind

  var body: some View {
    Label {
      Text(verbatim: primaryText)
        .bedrockType(.callout)
        .foregroundStyle(isWarning ? Brand.Colors.warningText : Brand.Colors.textMuted)
        .fixedSize(horizontal: false, vertical: true)
    } icon: {
      Image(systemName: symbolName)
        .foregroundStyle(isWarning ? Brand.Colors.warningText : Brand.Colors.textMuted)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
  }

  private var isWarning: Bool {
    switch kind {
    case .missingList: true
    case .partialRead: false
    }
  }

  private var symbolName: String {
    switch kind {
    case .missingList: "exclamationmark.triangle"
    case .partialRead: "info.circle"
    }
  }

  private var primaryText: String {
    switch kind {
    case .partialRead:
      Copy.reminders.sheet.partialReadNotice.text
    case .missingList(let title):
      Copy.reminders.sheet.missingList(title).text
    }
  }
}
