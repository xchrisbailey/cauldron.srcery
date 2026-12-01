import SwiftUI
import WidgetKit

/// Everything Cauldron shows outside the app: the brew timers' Live Activity (#169). The macros
/// widget (#183) left with the tracker (#278).
@main
struct CauldronWidgets: WidgetBundle {
  var body: some Widget {
    BrewTimerActivity()
  }
}
