#if DEBUG
  import Bedrock
  import SwiftUI

  /// A debug-only screen with Cauldron's colour roles and Bedrock's type scale, for checking the
  /// theme in both appearances.
  struct BrandPreview: View {
    private let columns = [GridItem(.adaptive(minimum: 72), spacing: Space.s2)]

    private let swatches: [(name: String, color: Color)] = [
      ("bg", Brand.Colors.bg), ("bgSurface", Brand.Colors.bgSurface),
      ("bgSubtle", Brand.Colors.bgSubtle), ("bgMuted", Brand.Colors.bgMuted),
      ("border", Brand.Colors.border), ("borderStrong", Brand.Colors.borderStrong),
      ("text", Brand.Colors.text), ("textMuted", Brand.Colors.textMuted),
      ("primary", Brand.Colors.primary), ("primarySubtle", Brand.Colors.primarySubtle),
      ("accent", Brand.Colors.accent), ("success", Brand.Colors.success),
      ("warning", Brand.Colors.warning), ("danger", Brand.Colors.danger),
      ("meal", Brand.Tags.mealFill), ("diet", Brand.Tags.dietFill),
    ]

    var body: some View {
      ScrollView {
        VStack(alignment: .leading, spacing: Space.s6) {
          LazyVGrid(columns: columns, alignment: .leading, spacing: Space.s2) {
            ForEach(swatches, id: \.name) { swatch in
              VStack(alignment: .leading, spacing: Space.s1) {
                RoundedRectangle(cornerRadius: Radius.sm)
                  .fill(swatch.color)
                  .frame(height: 28)
                  .overlay(
                    RoundedRectangle(cornerRadius: Radius.sm).stroke(Brand.Colors.border))
                Text(verbatim: swatch.name).bedrockType(.caption).lineLimit(1)
              }
            }
          }
          VStack(alignment: .leading, spacing: Space.s2) {
            ForEach(TypeStyle.all, id: \.name) { style in
              Text(verbatim: style.name).bedrockType(style)
            }
            HStack(spacing: Space.s4) {
              QuantityText("1 1/2", unit: "cups")
              QuantityText("350", unit: "°F")
              QuantityText("12:30")
            }
          }
        }
        .padding(Space.s5)
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .background(Brand.Colors.bg)
      .foregroundStyle(Brand.Colors.text)
    }
  }

  #Preview("Light") {
    BrandPreview().bedrockFontSet(.geist).preferredColorScheme(.light)
  }

  #Preview("Dark") {
    BrandPreview().bedrockFontSet(.geist).preferredColorScheme(.dark)
  }
#endif
