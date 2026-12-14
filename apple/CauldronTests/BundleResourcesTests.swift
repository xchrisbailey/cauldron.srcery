import CauldronKit
import Testing

@testable import Cauldron

#if canImport(UIKit)
  import UIKit
#elseif canImport(AppKit)
  import AppKit
#endif

/// Guards the Resources build phase in `project.yml`: a synced folder alone is not bundled.
struct BundleResourcesTests {
  @Test func assetCatalogueIsBundled() {
    #if canImport(UIKit)
      let colour = UIColor(named: "AccentColor", in: Brand.bundle, compatibleWith: nil)
    #else
      let colour = NSColor(named: "AccentColor", bundle: Brand.bundle)
    #endif
    #expect(colour != nil)
  }

  @Test(arguments: ["Geist-Variable", "GeistMono-Variable"])
  func fontsAreBundled(_ name: String) {
    #expect(Brand.bundle.url(forResource: name, withExtension: "ttf") != nil)
  }

  @Test func fontLicenceIsBundled() {
    #expect(Brand.bundle.url(forResource: "OFL", withExtension: "txt") != nil)
  }

  /// iOS answers `canOpenURL` for a scheme only when the app declares it in
  /// `LSApplicationQueriesSchemes` (project.yml), which is how Cauldron knows Macro Major is
  /// installed. Without the entry, Log in Macro Major could never appear.
  @Test func theMacroMajorQuerySchemeIsDeclared() {
    #if os(iOS)
      let schemes =
        Bundle.main.object(forInfoDictionaryKey: "LSApplicationQueriesSchemes")
        as? [String]
      #expect(schemes?.contains(MacroMajorLink.scheme) == true)
    #endif
  }
}
