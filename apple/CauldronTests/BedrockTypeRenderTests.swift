import Bedrock
import SwiftUI
import Testing

@testable import Cauldron

/// `.bedrockType(_:)` asks SwiftUI for Geist by Bedrock's family names. If a name stops
/// resolving, SwiftUI quietly falls back to the system font, which is exactly what Bedrock's
/// `system` set draws, so the two renderings must differ.
@MainActor
struct BedrockTypeRenderTests {
  private func pixels(_ view: some View) -> Data? {
    let renderer = ImageRenderer(
      content: view.environment(\.colorScheme, .light).environment(\.dynamicTypeSize, .large))
    renderer.scale = 1
    return renderer.cgImage?.dataProvider?.data as Data?
  }

  @Test(arguments: [TypeStyle.body, .title1, .code])
  func bedrockTypeDrawsTheBundledGeist(_ style: TypeStyle) {
    Brand.Fonts.register()
    let sample = Text(verbatim: "Wig 32 min").fixedSize().bedrockType(style)
    #expect(pixels(sample.bedrockFontSet(.geist)) != pixels(sample.bedrockFontSet(.system)))
  }
}
