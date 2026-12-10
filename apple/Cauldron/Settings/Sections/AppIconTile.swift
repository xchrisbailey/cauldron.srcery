import Bedrock
import CauldronKit
import SwiftUI

/// One selectable app icon tile with its squircle preview, name, and selection ring.
struct AppIconTile: View {
  let icon: AppIcon
  let isSelected: Bool
  let action: () -> Void

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    Button(action: action) {
      VStack(spacing: Space.s2) {
        Image(icon.previewAssetName)
          .resizable()
          .scaledToFit()
          .frame(width: 56, height: 56)
          .clipShape(.rect(cornerRadius: Radius.md))
          .overlay {
            RoundedRectangle(cornerRadius: Radius.md)
              .strokeBorder(Brand.Colors.border, lineWidth: 1)
          }
          .padding(Space.s1)
          .overlay {
            if isSelected {
              RoundedRectangle(cornerRadius: Radius.lg)
                .strokeBorder(Brand.Colors.primary, lineWidth: 2)
            }
          }
          .accessibilityHidden(true)

        Text(verbatim: icon.displayName.text)
          .bedrockType(.caption)
          .foregroundStyle(isSelected ? Brand.Colors.text : Brand.Colors.textMuted)
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
      }
      .frame(maxWidth: .infinity, minHeight: 44, alignment: .top)
      .contentShape(.rect(cornerRadius: Radius.md))
    }
    .buttonStyle(.plain)
    .accessibilityLabel(icon.displayName.text)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: isSelected)
  }
}

#if DEBUG
  #Preview("Light") {
    HStack(spacing: Space.s3) {
      AppIconTile(icon: .porcelainBrew, isSelected: true, action: {})
      AppIconTile(icon: .cobaltEnamel, isSelected: false, action: {})
    }
    .padding(Space.s4)
    .background(Brand.Colors.bg)
    .tint(Brand.Colors.primary)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .light)
  }

  #Preview("Dark") {
    HStack(spacing: Space.s3) {
      AppIconTile(icon: .castIron, isSelected: true, action: {})
      AppIconTile(icon: .openSimmer, isSelected: false, action: {})
    }
    .padding(Space.s4)
    .background(Brand.Colors.bg)
    .tint(Brand.Colors.primary)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .dark)
  }
#endif
