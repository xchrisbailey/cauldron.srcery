import Bedrock
import CauldronKit
import SwiftUI

/// What a section shows before it has anything in it: an icon and one line of copy that says
/// what to do first. The section's name is the navigation title around it.
struct EmptyState: View {
  let systemImage: String
  let message: CopyString
  @Environment(\.wording) private var wording

  var body: some View {
    ContentUnavailableView {
      Label {
        Text(verbatim: message.text(wording))
          .bedrockType(.body)
          .foregroundStyle(Brand.Colors.textMuted)
      } icon: {
        Image(systemName: systemImage)
          // Bedrock keeps coral `accent` for highlights and empty states.
          .foregroundStyle(Brand.Colors.accent)
      }
    }
    .background(Brand.Colors.bg)
  }
}

#Preview("Light") {
  EmptyState(
    systemImage: AppDestination.recipes.systemImage, message: Copy.recipes.empty
  )
  .bedrockFontSet(.geist)
  .preferredColorScheme(.light)
}

#Preview("Dark") {
  EmptyState(
    systemImage: AppDestination.recipes.systemImage, message: Copy.recipes.empty
  )
  .bedrockFontSet(.geist)
  .preferredColorScheme(.dark)
}
