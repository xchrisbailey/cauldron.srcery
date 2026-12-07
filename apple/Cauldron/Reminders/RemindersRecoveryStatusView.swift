import Bedrock
import CauldronKit
import SwiftUI

/// Focused in-sheet recovery screen when Reminders access is denied, restricted, or has no
/// editable lists. Omits the ingredient checklist and Send button while blocked.
struct RemindersRecoveryStatusView: View {
  enum Kind: Equatable {
    case denied
    case restricted
    case noLists
  }

  @Environment(\.openURL) private var openURL
  let kind: Kind

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Space.s4) {
        Image(systemName: symbolName)
          .bedrockType(.title1)
          .foregroundStyle(iconColor)
          .accessibilityHidden(true)
        Text(verbatim: message.text)
          .bedrockType(.body)
          .foregroundStyle(Brand.Colors.text)
          .fixedSize(horizontal: false, vertical: true)
        if kind == .denied {
          Button(action: openSettings) {
            Text(verbatim: RemindersSettingsLink.openSettingsLabel.text)
              .frame(maxWidth: .infinity)
          }
          .buttonStyle(.brandProminent)
        }
      }
      .brandCard(padding: Space.s5)
      .padding(Space.s4)
    }
    .scrollBounceBehavior(.basedOnSize)
    .background(Brand.Colors.bg)
  }

  private var symbolName: String {
    switch kind {
    case .denied, .restricted: "exclamationmark.triangle"
    case .noLists: "checklist"
    }
  }

  private var iconColor: Color {
    switch kind {
    case .denied, .restricted: Brand.Colors.warningText
    case .noLists: Brand.Colors.accent
    }
  }

  private var message: CopyString {
    switch kind {
    case .denied:
      RemindersSettingsLink.deniedMessage
    case .restricted:
      Copy.reminders.settings.restricted
    case .noLists:
      Copy.reminders.settings.noLists
    }
  }

  private func openSettings() {
    guard let url = RemindersSettingsLink.settingsURL else { return }
    openURL(url)
  }
}

#if DEBUG
  #Preview("Denied Light") {
    RemindersRecoveryStatusView(kind: .denied)
      .bedrockFontSet(.geist)
      .environment(\.colorScheme, .light)
  }

  #Preview("Denied Dark") {
    RemindersRecoveryStatusView(kind: .denied)
      .bedrockFontSet(.geist)
      .environment(\.colorScheme, .dark)
  }

  #Preview("No Lists Light") {
    RemindersRecoveryStatusView(kind: .noLists)
      .bedrockFontSet(.geist)
      .environment(\.colorScheme, .light)
  }
#endif
