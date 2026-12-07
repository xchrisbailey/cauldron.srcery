extension Copy {
  /// The Apple Reminders integration, starting with per-device list selection in Settings.
  /// Native-only and plain: controls, status and errors read the same in both wordings.
  public struct Reminders: Sendable {
    public let settings = Settings()
    public let recipe = Recipe()
    public let sheet = Sheet()

    public init() {}

    public struct Recipe: Sendable {
      public let addAction = plain("Add to Reminders")

      public init() {}

      public func added(_ count: Int, to list: String) -> CopyString {
        plain(count == 1 ? "Added 1 item to \(list)." : "Added \(count) items to \(list).")
      }
    }

    public struct Sheet: Sendable {
      public let title = plain("Add to Reminders")
      public let cancel = plain("Cancel")
      public let setupTitle = plain("Allow access to Reminders")
      public let setupBody = plain(
        "Cauldron needs access to your Reminders lists so you can pick one and add ingredients. Nothing is added until you confirm."
      )
      public let setupButton = plain("Allow access to Reminders")
      public let chooseListPrompt = plain("Choose a Reminders list for this device.")
      public let listAccessibilityLabel = plain("Reminders list")
      public let oneOffHint = plain("For this send only")
      public let partialReadNotice = plain(
        "Some lines from a newer version of Cauldron couldn't be read and were left out."
      )
      public let selectAll = plain("Select all")
      public let deselectAll = plain("Deselect all")
      public let selectItemsPrompt = plain("Select items to add")

      public init() {}

      public func selectedCount(_ selected: Int, total: Int) -> CopyString {
        plain("\(selected) of \(total) selected")
      }

      public func addItems(_ count: Int, to list: String) -> CopyString {
        plain(count == 1 ? "Add 1 item to \(list)" : "Add \(count) items to \(list)")
      }

      public func missingList(_ list: String) -> CopyString {
        plain("\(list) isn't available anymore. Pick another list to continue.")
      }

      public func saveFailed(_ list: String) -> CopyString {
        plain("Couldn't add items to \(list). Try again.")
      }
    }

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
