import Foundation

/// A `macromajor://log` link: a saved recipe's per-serving macros, handed to Macro Major, which
/// confirms the servings, Meal and Day with the cook before logging anything.
///
/// The query contract belongs to Macro Major's Log link (its ADR 0005), so only its documented
/// parts go in: `name`, the four macros, `source` and `estimated`. Macro Major rejects a link
/// with no usable nutrition, which is why one with every macro unknown or zero has none.
public enum MacroMajorLink {
  /// The scheme Macro Major answers. Cauldron declares it under `LSApplicationQueriesSchemes`
  /// (`project.yml`), so it may ask whether Macro Major is installed.
  public static let scheme = "macromajor"

  /// The bare link, for that question; it carries no meal, so Macro Major never sees it.
  public static let address = "macromajor://log"

  /// The recipe's title, per-serving macros and whether they were estimated, as a Log link.
  /// Returns nil when there is nothing to log: no known macro, or no known macro above zero.
  public static func url(title: String, macros: Macros, estimated: Bool) -> URL? {
    var items: [URLQueryItem] = []
    let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
    if !name.isEmpty {
      items.append(URLQueryItem(name: "name", value: name))
    }

    var hasPositive = false
    for key in MacroKey.allCases {
      // Negative and non-finite numbers are not nutrition; Macro Major would reject the link.
      guard let value = macros[key], value.isFinite, value >= 0 else { continue }
      hasPositive = hasPositive || value > 0
      items.append(URLQueryItem(name: key.rawValue, value: formatted(value)))
    }
    guard hasPositive else { return nil }

    items.append(URLQueryItem(name: "source", value: "cauldron"))
    if estimated {
      items.append(URLQueryItem(name: "estimated", value: "true"))
    }

    var components = URLComponents()
    components.scheme = scheme
    components.host = "log"
    components.queryItems = items
    return components.url
  }

  /// A whole number without the trailing ".0" the web app's copy also drops, so "420 kcal" is
  /// `420` rather than `420.0`; fractions keep their digits.
  private static func formatted(_ value: Double) -> String {
    value == value.rounded() && abs(value) < 1e15 ? String(Int(value)) : String(value)
  }
}
