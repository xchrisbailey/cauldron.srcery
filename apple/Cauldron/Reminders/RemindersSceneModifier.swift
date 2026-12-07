#if os(macOS)
  import AppKit
#endif
import SwiftUI

/// Injects `RemindersService` into a scene and refreshes when the scene becomes active without
/// tying store observation lifetime to any single window.
private struct RemindersSceneModifier: ViewModifier {
  let reminders: RemindersService
  @Environment(\.scenePhase) private var scenePhase

  func body(content: Content) -> some View {
    content
      .environment(reminders)
      .task {
        reminders.startObserving()
        await reminders.refresh()
      }
      .onChange(of: scenePhase) { _, phase in
        guard phase == .active else { return }
        Task { await reminders.refresh() }
      }
      #if os(macOS)
        .onReceive(
          NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
        ) { _ in
          Task { await reminders.refresh() }
        }
      #endif
  }
}

extension View {
  func remindersScene(_ reminders: RemindersService) -> some View {
    modifier(RemindersSceneModifier(reminders: reminders))
  }
}
