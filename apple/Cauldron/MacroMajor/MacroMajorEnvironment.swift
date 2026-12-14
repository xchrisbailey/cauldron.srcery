import SwiftUI

extension EnvironmentValues {
  /// Opens Macro Major's log link. Unavailable in a preview or a test that doesn't inject one, and
  /// on the Mac, so the recipe page then offers no Log in Macro Major.
  @Entry var macroMajor: MacroMajorLauncher = .unavailable
}
