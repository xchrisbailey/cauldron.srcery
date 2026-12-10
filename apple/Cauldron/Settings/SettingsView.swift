import Bedrock
import CauldronImports
import CauldronKit
import SwiftUI

/// Settings: appearance, the Magic words switch, the iCloud status, and one section for each feature that adds its own
/// (reminders, export, AI). Those are views of their own in
/// `Sections/`, so replacing one doesn't touch this file.
struct SettingsView: View {
  @AppStorage(AppearanceChoice.storageKey) private var appearance = AppearanceChoice.standard
  @AppStorage(MagicWords.storageKey) private var magicWords = false
  @Environment(SyncStatusModel.self) private var sync

  var body: some View {
    NavigationStack {
      Form {
        Section {
          Picker(selection: $appearance) {
            ForEach(AppearanceChoice.allCases) { choice in
              Text(verbatim: choice.label.text)
                .bedrockType(.callout)
                .tag(choice)
            }
          } label: {
            Text(verbatim: Copy.settings.appearance.title.text)
              .bedrockType(.body)
          }
          .pickerStyle(.segmented)
          .labelsHidden()
          .listRowBackground(Brand.Colors.bgSurface)
        } header: {
          Text(verbatim: Copy.settings.appearance.title.text)
            .bedrockType(.caption)
        } footer: {
          Text(verbatim: Copy.settings.appearance.hint.text)
            .bedrockType(.caption)
        }

        AppIconSection()

        Section {
          Toggle(isOn: $magicWords) {
            Text(verbatim: Copy.settings.wording.magicWords.text)
              .bedrockType(.body)
          }
          .listRowBackground(Brand.Colors.bgSurface)
        } header: {
          Text(verbatim: Copy.settings.wording.title.text)
            .bedrockType(.caption)
        } footer: {
          Text(verbatim: Copy.settings.wording.magicWordsNote.text)
            .bedrockType(.caption)
        }

        Section {
          SyncStatusRow(status: sync.status)
            .listRowBackground(Brand.Colors.bgSurface)
        } header: {
          Text(verbatim: Copy.settings.iCloud.title.text)
            .bedrockType(.caption)
        }

        RemindersSection()
        ExportSection()
        AIQuotaSection()
      }
      .formStyle(.grouped)
      .brandSectionSpacing()
      .scrollContentBackground(.hidden)
      .readingColumn(maxWidth: ReadingColumn.form)
      .background(Brand.Colors.bg)
      .navigationTitle(Copy.settings.title.text)
    }
  }
}

/// The iCloud status line.
struct SyncStatusRow: View {
  let status: ICloudStatus

  var body: some View {
    Label {
      Text(verbatim: status.message.text)
        .bedrockType(.body)
    } icon: {
      Image(systemName: status.systemImage)
        .foregroundStyle(
          status.needsAttention ? Brand.Colors.warningText : Brand.Colors.successText)
    }
    .accessibilityElement(children: .combine)
  }
}

#Preview {
  SettingsView()
    .environment(SyncStatusModel(account: LiveICloudAccount(mode: .inMemory)))
    .environment(RecipeAIService.offline())
}
