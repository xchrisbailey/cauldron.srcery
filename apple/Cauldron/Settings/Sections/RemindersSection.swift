import Bedrock
import CauldronKit
import SwiftUI

/// Settings section for choosing this device's default Apple Reminders list.
/// Never requests access automatically on appear; only an explicit tap triggers the prompt.
struct RemindersSection: View {
  @Environment(RemindersService.self) private var reminders: RemindersService?
  @Environment(\.openURL) private var openURL
  @State private var fallback = RemindersService.inMemory()

  private var service: RemindersService {
    reminders ?? fallback
  }

  var body: some View {
    Section {
      switch service.authorization {
      case .notDetermined:
        Button(Copy.reminders.settings.allowAccess.text, action: requestAccess)
          .bedrockType(.body)
      case .authorized:
        if service.writableLists.isEmpty {
          Text(verbatim: Copy.reminders.settings.noLists.text)
            .bedrockType(.callout)
            .foregroundStyle(Brand.Colors.textMuted)
        } else {
          if case .missing(let fallbackTitle) = service.resolution {
            Label {
              Text(verbatim: Copy.reminders.settings.missingList(fallbackTitle).text)
                .bedrockType(.callout)
                .foregroundStyle(Brand.Colors.warningText)
            } icon: {
              Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(Brand.Colors.warningText)
            }
            .accessibilityElement(children: .combine)
          }
          RemindersListPickerRow(service: service)
        }
      case .denied:
        Text(verbatim: deniedMessage.text)
          .bedrockType(.callout)
          .foregroundStyle(Brand.Colors.textMuted)
        Button(openSettingsLabel.text, action: openSystemSettings)
          .bedrockType(.body)
      case .restricted:
        Text(verbatim: Copy.reminders.settings.restricted.text)
          .bedrockType(.callout)
          .foregroundStyle(Brand.Colors.textMuted)
      }
    } header: {
      Text(verbatim: Copy.reminders.settings.title.text)
        .bedrockType(.caption)
    } footer: {
      Text(verbatim: Copy.reminders.settings.footer.text)
        .bedrockType(.caption)
    }
    .brandFormRows()
  }

  private func requestAccess() {
    Task {
      await service.requestAccess()
    }
  }

  private func openSystemSettings() {
    guard let url = settingsURL else { return }
    openURL(url)
  }

  private var deniedMessage: CopyString {
    #if os(iOS)
      Copy.reminders.settings.deniedPhone
    #else
      Copy.reminders.settings.deniedMac
    #endif
  }

  private var openSettingsLabel: CopyString {
    #if os(iOS)
      Copy.reminders.settings.openSettingsPhone
    #else
      Copy.reminders.settings.openSettingsMac
    #endif
  }

  private var settingsURL: URL? {
    #if os(iOS)
      URL(string: UIApplication.openSettingsURLString)
    #else
      URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders")
    #endif
  }
}

#if DEBUG
  #Preview("Light") {
    Form {
      RemindersSection()
    }
    .formStyle(.grouped)
    .brandForm()
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .light)
  }

  #Preview("Dark") {
    Form {
      RemindersSection()
    }
    .formStyle(.grouped)
    .brandForm()
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .dark)
  }
#endif
