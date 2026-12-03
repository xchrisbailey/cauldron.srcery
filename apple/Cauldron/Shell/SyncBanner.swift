import Bedrock
import SwiftUI

/// A line across the top of the app when iCloud needs the cook's attention (signed out, or
/// full). It says the data is safe; Settings has the same line for the rest of the time.
struct SyncBanner: View {
  let status: ICloudStatus

  var body: some View {
    if status.needsAttention {
      Label {
        Text(verbatim: status.message.text)
          .bedrockType(.callout)
          .foregroundStyle(Brand.Colors.text)
      } icon: {
        Image(systemName: status.systemImage)
          .foregroundStyle(Brand.Colors.warningText)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, Space.s4)
      .padding(.vertical, Space.s2)
      .background(Brand.Colors.bgSurface)
      .overlay(alignment: .bottom) { Brand.Colors.border.frame(height: 1) }
    }
  }
}

#Preview("Signed out") {
  SyncBanner(status: .signedOut)
    .bedrockFontSet(.geist)
    .preferredColorScheme(.light)
}

#Preview("Signed out (Dark)") {
  SyncBanner(status: .signedOut)
    .bedrockFontSet(.geist)
    .preferredColorScheme(.dark)
}

#Preview("Full") {
  SyncBanner(status: .full)
    .bedrockFontSet(.geist)
}
