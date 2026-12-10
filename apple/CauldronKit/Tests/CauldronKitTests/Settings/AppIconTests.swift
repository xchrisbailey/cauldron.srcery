import CauldronKit
import Testing

@Suite("App icon")
struct AppIconTests {
  @Test func defaultIconIsPorcelainBrew() {
    #expect(AppIcon.defaultIcon == .porcelainBrew)
    #expect(AppIcon.porcelainBrew.alternateIconName == nil)
  }

  @Test func allCasesHaveUniqueRawValuesAlternateNamesAndPreviews() {
    let all = AppIcon.allCases
    #expect(all == [.porcelainBrew, .cobaltEnamel, .castIron, .openSimmer])
    #expect(Set(all.map(\.rawValue)).count == all.count)
    #expect(Set(all.map(\.previewAssetName)).count == all.count)
    #expect(all.compactMap(\.alternateIconName) == ["CobaltEnamel", "CastIron", "OpenSimmer"])
  }

  @Test func resolvesFromAlternateIconNameWithDefaultFallback() {
    #expect(AppIcon(alternateIconName: nil) == .porcelainBrew)
    #expect(AppIcon(alternateIconName: "CobaltEnamel") == .cobaltEnamel)
    #expect(AppIcon(alternateIconName: "CastIron") == .castIron)
    #expect(AppIcon(alternateIconName: "OpenSimmer") == .openSimmer)
    #expect(AppIcon(alternateIconName: "UnknownIcon") == .porcelainBrew)
  }

  @Test func resolvesFromStoredRawValueWithDefaultFallback() {
    for icon in AppIcon.allCases {
      #expect(AppIcon.resolve(storedRawValue: icon.rawValue) == icon)
    }
    #expect(AppIcon.resolve(storedRawValue: nil) == .porcelainBrew)
    #expect(AppIcon.resolve(storedRawValue: "bubbles") == .porcelainBrew)
  }

  @Test func copyNamesArePlainAndIdenticalAcrossWordings() {
    for icon in AppIcon.allCases {
      #expect(icon.displayName.tone == .plain)
      #expect(icon.displayName.text(.everyday) == icon.displayName.text(.magic))
    }
    #expect(Copy.settings.appIcon.title == .plain("App icon"))
    #expect(Copy.settings.appIcon.porcelainBrew == .plain("Porcelain Brew"))
    #expect(Copy.settings.appIcon.cobaltEnamel == .plain("Cobalt Enamel"))
    #expect(Copy.settings.appIcon.castIron == .plain("Cast Iron"))
    #expect(Copy.settings.appIcon.openSimmer == .plain("Open Simmer"))
    #expect(Copy.settings.appIcon.missingAsset("X").tone == .plain)
  }
}
