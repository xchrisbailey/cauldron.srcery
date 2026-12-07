import Bedrock
import CauldronImports
import CauldronKit
import SwiftData
import SwiftUI
import Testing

@testable import Cauldron

#if DEBUG
  @MainActor
  @Suite("Reminders views")
  struct RemindersViewsTests {
    private func list(
      id: String,
      title: String,
      sourceID: String = "icloud",
      sourceTitle: String = "iCloud",
      isDefaultSource: Bool = true
    ) -> RemindersListSummary {
      RemindersListSummary(
        id: id,
        title: title,
        sourceID: sourceID,
        sourceTitle: sourceTitle,
        isDefaultSource: isDefaultSource,
        isWritable: true
      )
    }

    private func renders(_ view: some View, width: CGFloat = 390, height: CGFloat = 700) -> Bool {
      ImageRenderer(content: view.frame(width: width, height: height)).cgImage != nil
    }

    @Test func remindersSectionRendersEveryAuthorizationAndResolutionStateInBothAppearances() async
    {
      let groceries = list(id: "g1", title: "Groceries")
      let work = list(
        id: "w1",
        title: "Errands",
        sourceID: "work",
        sourceTitle: "Work",
        isDefaultSource: false
      )

      let states: [(label: String, store: InMemoryRemindersStore, initial: RemindersTargetList?)] =
        [
          ("notDetermined", InMemoryRemindersStore(authorization: .notDetermined), nil),
          ("denied", InMemoryRemindersStore(authorization: .denied), nil),
          ("restricted", InMemoryRemindersStore(authorization: .restricted), nil),
          ("authorizedEmpty", InMemoryRemindersStore(authorization: .authorized, lists: []), nil),
          (
            "authorizedSingleSourceUnset",
            InMemoryRemindersStore(authorization: .authorized, lists: [groceries]),
            nil
          ),
          (
            "authorizedMultiSourceResolved",
            InMemoryRemindersStore(authorization: .authorized, lists: [groceries, work]),
            RemindersTargetList(groceries)
          ),
          (
            "authorizedMissingList",
            InMemoryRemindersStore(authorization: .authorized, lists: [groceries]),
            RemindersTargetList(
              calendarIdentifier: "gone",
              title: "Weekly Shop",
              sourceTitle: "iCloud"
            )
          ),
        ]

      for state in states {
        let service = RemindersService(
          store: state.store,
          preferences: InMemoryTargetListStore(initial: state.initial)
        )
        await service.refresh()

        for scheme in [ColorScheme.light, .dark] {
          let view = Form {
            RemindersSection()
          }
          .formStyle(.grouped)
          .brandForm()
          .bedrockFontSet(.geist)
          .environment(service)
          .environment(\.colorScheme, scheme)
          #expect(renders(view), "\(state.label) in \(scheme)")
        }
      }
    }

    @Test func settingsViewRendersWithAndWithoutRemindersEnvironmentInBothAppearances() throws {
      let container = try CauldronStore.container(.inMemory)
      let sync = SyncStatusModel(account: FakeICloudAccount(.synced))
      let reminders = RemindersService.inMemory()

      for scheme in [ColorScheme.light, .dark] {
        let withEnv = SettingsView()
          .environment(sync)
          .environment(RecipeAIService.offline())
          .environment(reminders)
          .modelContainer(container)
          .environment(\.colorScheme, scheme)
        #expect(renders(withEnv, width: 420, height: 800), "with env in \(scheme)")

        let withoutEnv = SettingsView()
          .environment(sync)
          .environment(RecipeAIService.offline())
          .modelContainer(container)
          .environment(\.colorScheme, scheme)
        #expect(renders(withoutEnv, width: 420, height: 800), "without env in \(scheme)")
      }
    }

    @Test func remindersSectionRendersAtAccessibilityTextSize() async {
      let store = InMemoryRemindersStore(
        authorization: .authorized,
        lists: [list(id: "g1", title: "Groceries")]
      )
      let service = RemindersService(
        store: store,
        preferences: InMemoryTargetListStore(
          initial: RemindersTargetList(
            calendarIdentifier: "gone",
            title: "Very Long Reminders List Name That Wraps",
            sourceTitle: "iCloud"
          )
        )
      )
      await service.refresh()

      let view = Form {
        RemindersSection()
      }
      .formStyle(.grouped)
      .brandForm()
      .bedrockFontSet(.geist)
      .environment(service)
      .environment(\.dynamicTypeSize, .accessibility3)
      #expect(renders(view, width: 390, height: 800))
    }
  }
#endif
