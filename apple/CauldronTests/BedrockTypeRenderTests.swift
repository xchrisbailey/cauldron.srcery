import Bedrock
import SwiftUI
import Testing

@testable import Cauldron

/// `.bedrockType(_:)` asks SwiftUI for Geist by Bedrock's family names. These draw the same text
/// through it and straight from the bundled files, and the two must match: if the names stop
/// resolving, SwiftUI quietly falls back to the system font.
@MainActor
struct BedrockTypeRenderTests {
  private func pixels(_ view: some View) -> Data? {
    let renderer = ImageRenderer(content: view.environment(\.colorScheme, .light))
    renderer.scale = 1
    return renderer.cgImage?.dataProvider?.data as Data?
  }

  @Test(arguments: [(TypeStyle.body, Brand.Fonts.Family.ui), (TypeStyle.code, .mono)])
  func bedrockTypeDrawsTheBundledGeist(_ style: TypeStyle, _ family: Brand.Fonts.Family) {
    Brand.Fonts.register()
    let sample = Text(verbatim: "Wig 32 min").fixedSize()
    let viaBedrock = sample.bedrockType(style).bedrockFontSet(.geist)
      .environment(\.dynamicTypeSize, .large)
    let direct = sample.font(
      Font(
        Brand.Fonts.ctFont(family, size: style.size, weight: Brand.Fonts.weightValue(style.weight)))
    )
    let system = sample.font(
      .system(size: style.size, design: family == .mono ? .monospaced : .default))
    #expect(pixels(viaBedrock) != pixels(system))
    #expect(pixels(viaBedrock) == pixels(direct))
  }
}
