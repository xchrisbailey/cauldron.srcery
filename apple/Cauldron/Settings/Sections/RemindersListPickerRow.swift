import Bedrock
import CauldronKit
import SwiftUI

/// Native picker for choosing this device's default Apple Reminders list.
struct RemindersListPickerRow: View {
  @Bindable var service: RemindersService

  var body: some View {
    Picker(selection: $service.pickerChoice) {
      Text(verbatim: Copy.reminders.settings.noneOption.text)
        .bedrockType(.body)
        .tag(RemindersPickerChoice.none)
      if case .missing(let fallbackTitle) = service.resolution {
        Text(verbatim: fallbackTitle)
          .bedrockType(.body)
          .tag(RemindersPickerChoice.missing)
      }
      Divider()
      if service.showsSourceHeaders {
        ForEach(service.groups) { group in
          Section {
            ForEach(group.lists) { list in
              RemindersListOptionLabel(list: list)
                .tag(RemindersPickerChoice.list(list.id))
            }
          } header: {
            Text(verbatim: group.sourceTitle)
              .bedrockType(.caption)
          }
        }
      } else {
        ForEach(service.writableLists) { list in
          RemindersListOptionLabel(list: list)
            .tag(RemindersPickerChoice.list(list.id))
        }
      }
    } label: {
      Text(verbatim: Copy.reminders.settings.listLabel.text)
        .bedrockType(.body)
    }
  }
}
