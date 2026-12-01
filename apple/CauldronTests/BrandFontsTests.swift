import Bedrock
import CoreText
import SwiftUI
import Testing

@testable import Cauldron

struct BrandFontsTests {
  @Test func bundledFontsRegister() {
    #expect(Brand.Fonts.register())
  }

  @Test func bothFamiliesResolve() {
    Brand.Fonts.register()
    #expect(
      CTFontCopyFamilyName(Brand.Fonts.ctFont(.ui, size: 15, weight: 400)) as String == "Geist")
    #expect(
      CTFontCopyFamilyName(Brand.Fonts.ctFont(.mono, size: 13, weight: 500)) as String
        == "Geist Mono")
  }

  @Test func weightsAreVariationValues() {
    Brand.Fonts.register()
    let section = Brand.Fonts.ctFont(.ui, size: 20, weight: 650)
    let variation = CTFontCopyVariation(section) as? [NSNumber: NSNumber]
    #expect(variation?[NSNumber(value: Brand.Fonts.weightAxis)] == 650)
  }

  /// `.bedrockType(_:)` looks fonts up by Bedrock's family names, so the registered files must
  /// answer to them.
  @Test func bedrockGeistFamiliesResolve() throws {
    Brand.Fonts.register()
    for family in [try #require(FontSet.geist.sans), try #require(FontSet.geist.mono)] {
      let descriptor = CTFontDescriptorCreateWithAttributes(
        [kCTFontFamilyNameAttribute: family] as CFDictionary)
      let font = CTFontCreateWithFontDescriptor(descriptor, 12, nil)
      #expect(CTFontCopyFamilyName(font) as String == family)
    }
  }

  @Test func codeIsMonoAndTheRestIsGeist() {
    #expect(Brand.Fonts.family(for: .code) == .mono)
    #expect(Brand.Fonts.family(for: .body) == .ui)
    #expect(Brand.Fonts.family(for: .title1) == .ui)
  }

  @Test func bedrockWeightsBecomeVariationValues() {
    #expect(Brand.Fonts.weightValue(TypeStyle.title1.weight) == 700)
    #expect(Brand.Fonts.weightValue(TypeStyle.title2.weight) == 600)
    #expect(Brand.Fonts.weightValue(TypeStyle.body.weight) == 400)
    #expect(Brand.Fonts.weightValue(TypeStyle.caption.weight) == 500)
  }
}
