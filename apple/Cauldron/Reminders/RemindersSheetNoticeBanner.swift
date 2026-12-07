import Bedrock
import CauldronKit
import SwiftUI

/// Non-ready or partial-read informational notice shown inside the Reminders review sheet.
struct RemindersSheetNoticeBanner: View {
  enum Kind: Equatable {
    case partialRead
    case notDetermined
    case denied
    case restricted
    case noLists
    case missingList(String)
    case noListSelected
  }

  let kind: Kind

  var body: some View {
    Label {
      VStack(alignment: .leading, spacing: Space.s1) {
        Text(verbatim: primaryText)
          .bedrockType(.callout)
          .foregroundStyle(isWarning ? Brand.Colors.warningText : Brand.Colors.textMuted)
        if let secondaryText {
          Text(verbatim: secondaryText)
            .bedrockType(.caption)
            .foregroundStyle(Brand.Colors.textMuted)
        }
      }
    } icon: {
      Image(systemName: symbolName)
        .foregroundStyle(isWarning ? Brand.Colors.warningText : Brand.Colors.textMuted)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
  }

  private var isWarning: Bool {
    switch kind {
    case .denied, .restricted, .noLists, .missingList: true
    case .partialRead, .notDetermined, .noListSelected: false
    }
  }

  private var symbolName: String {
    switch kind {
    case .denied, .restricted, .noLists, .missingList: "exclamationmark.triangle"
    case .partialRead: "info.circle"
    case .notDetermined: "checklist"
    case .noListSelected: "list.bullet"
    }
  }

  private var primaryText: String {
    switch kind {
    case .partialRead:
      Copy.reminders.sheet.partialReadNotice.text
    case .notDetermined:
      Copy.reminders.settings.allowAccess.text
    case .denied:
      #if os(iOS)
        Copy.reminders.settings.deniedPhone.text
      #else
        Copy.reminders.settings.deniedMac.text
      #endif
    case .restricted:
      Copy.reminders.settings.restricted.text
    case .noLists:
      Copy.reminders.settings.noLists.text
    case .missingList(let title):
      Copy.reminders.settings.missingList(title).text
    case .noListSelected:
      Copy.reminders.settings.footer.text
    }
  }

  private var secondaryText: String? {
    switch kind {
    case .notDetermined:
      Copy.reminders.settings.footer.text
    case .partialRead, .denied, .restricted, .noLists, .missingList, .noListSelected:
      nil
    }
  }
}
