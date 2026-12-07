extension Copy {
  /// The Apple Reminders integration, starting with per-device list selection in Settings.
  /// Native-only and plain: controls, status and errors read the same in both wordings.
  public struct Reminders: Sendable {
    public let settings = Settings()

    public init() {}

    public struct Settings: Sendable {
      public let title = plain("Reminders")
      public let footer = plain(
        "Applies to this device only. Cauldron adds new reminders and never changes existing ones."
      )
      public let allowAccess = plain("Allow access to Reminders")
      public let listLabel = plain("List")
      public let noneOption = plain("None")
      public let deniedPhone = plain(
        "Cauldron doesn't have access to Reminders. Turn it on in Settings to choose a list.")
      public let openSettingsPhone = plain("Open Settings")
      public let deniedMac = plain(
        "Cauldron doesn't have access to Reminders. Turn it on in System Settings to choose a list."
      )
      public let openSettingsMac = plain("Open System Settings")
      public let restricted = plain("Reminders access is restricted on this device.")
      public let noLists = plain(
        "No editable lists in Reminders. Create one in the Reminders app, then come back here."
      )

      public init() {}

      public func missingList(_ list: String) -> CopyString {
        plain("\(list) isn't available in Reminders anymore. Choose another list.")
      }
    }
  }
}
