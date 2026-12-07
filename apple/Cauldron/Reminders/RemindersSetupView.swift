import Bedrock
import CauldronKit
import SwiftUI

/// In-sheet permission prompt shown when Reminders authorization is still `.notDetermined`,
/// avoiding a cold system TCC dialog before the cook chooses to grant access.
struct RemindersSetupView: View {
  let isRequesting: Bool
  let onRequestAccess: () -> Void

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Space.s4) {
        Image(systemName: "checklist")
          .bedrockType(.title1)
          .foregroundStyle(Brand.Colors.accent)
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: Space.s2) {
          Text(verbatim: Copy.reminders.sheet.setupTitle.text)
            .bedrockType(.title2)
            .foregroundStyle(Brand.Colors.text)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
          Text(verbatim: Copy.reminders.sheet.setupBody.text)
            .bedrockType(.body)
            .foregroundStyle(Brand.Colors.textMuted)
            .fixedSize(horizontal: false, vertical: true)
        }
        Button(action: onRequestAccess) {
          HStack(spacing: Space.s2) {
            if isRequesting {
              ProgressView()
                .controlSize(.small)
                .tint(Brand.Colors.onPrimary)
            }
            Text(verbatim: Copy.reminders.sheet.setupButton.text)
          }
          .frame(maxWidth: .infinity)
        }
        .buttonStyle(.brandProminent)
        .disabled(isRequesting)
      }
      .brandCard(padding: Space.s5)
      .padding(Space.s4)
    }
    .scrollBounceBehavior(.basedOnSize)
    .background(Brand.Colors.bg)
  }
}

#if DEBUG
  #Preview("Light") {
    RemindersSetupView(isRequesting: false) {}
      .bedrockFontSet(.geist)
      .environment(\.colorScheme, .light)
  }

  #Preview("Dark") {
    RemindersSetupView(isRequesting: false) {}
      .bedrockFontSet(.geist)
      .environment(\.colorScheme, .dark)
  }
#endif
