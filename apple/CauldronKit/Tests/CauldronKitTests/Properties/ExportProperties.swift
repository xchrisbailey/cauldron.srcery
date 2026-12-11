import CauldronKit
import Foundation
import TearPBT
import TearPBTSwiftTesting
import Testing

@Suite("Export properties")
struct ExportProperties {
  /// An export reads back as what was written: the same bytes again, and moments to the
  /// millisecond.
  @Test(.tearProperty())
  func exportRoundTrips() throws {
    let ingredient = Gen.record { d in
      ExportedIngredient(
        section: try d.draw(Gen.option(Gens.text)),
        quantity: try d.draw(
          Gen.option(Gens.quantity.map { ExportedQuantity(min: $0.min, max: $0.max) })),
        unit: try d.draw(Gen.option(Gen.constantFrom("tsp", "fl_oz", "from-a-newer-build"))),
        item: try d.draw(Gens.text), note: try d.draw(Gen.option(Gens.text)),
        optional: try d.draw(.bool()), original: try d.draw(Gens.text),
        itemKey: try d.draw(Gens.text))
    }
    let recipe = Gen.record { d in
      ExportedRecipe(
        id: UUID(), title: try d.draw(Gens.text), summary: try d.draw(Gen.option(Gens.text)),
        servings: try d.draw(Gen.option(Gen.int(in: 0...12))),
        source: ExportedSource(
          platform: "web", url: try d.draw(Gen.option(Gens.text)),
          fetchedAt: try d.draw(Gen.option(Gens.moment))),
        macros: ExportedMacros(calories: try d.draw(Gen.option(Gen.float64(in: 0...5000)))),
        macrosPending: false, ingredients: try d.draw(Gen.array(ingredient, maxLength: 3)),
        steps: [
          ExportedStep(
            text: try d.draw(Gens.text),
            timerSeconds: try d.draw(Gen.option(Gen.int(in: 1...3600))))
        ],
        tagIds: [],
        lastCookedOn: LocalDate(year: 2026, month: 2, day: try d.draw(.int(in: 1...28))),
        deletedAt: try d.draw(Gen.option(Gens.moment)), createdAt: try d.draw(Gens.moment),
        updatedAt: try d.draw(Gens.moment))
    }
    try checkProperty(Gen.tuple(Gens.moment, Gen.array(recipe, maxLength: 2))) { cx, input in
      let export = CauldronExport(
        exportedAt: input.0, app: ExportedApp(name: "Cauldron"), recipes: input.1)
      let data = try export.encoded()
      let back: CauldronExport
      do {
        back = try CauldronExport.decode(data)
      } catch {
        try cx.fail("\(error) reading \(String(decoding: data.prefix(300), as: UTF8.self))")
      }
      try cx.assert(try back.encoded() == data, "writing it again changed the bytes")
      try cx.assert(
        back.exportedAt == ExportCoding.milliseconds(input.0),
        "exportedAt \(input.0.timeIntervalSince1970) read back as \(back.exportedAt.timeIntervalSince1970)"
      )
    }
  }

  private static let unzip = "/usr/bin/unzip"

  /// Every archive the writer makes passes Info-ZIP's own check, CRCs included.
  @Test(
    .enabled(if: FileManager.default.isExecutableFile(atPath: unzip)), .tearProperty(maxRuns: 60))
  func zipPassesUnzip() throws {
    let name = Gen.frequency([
      (weight: 3, gen: Gen.string(minLength: 1, maxLength: 10, charset: .alphanumeric)),
      (weight: 1, gen: Gen.string(minLength: 1, maxLength: 6, charset: .unicode)),
      (weight: 1, gen: Gen.constantFrom("photos/a.jpg", "a b.json", "ü.txt", "x/y/z")),
    ])
    let entries = Gen.uniqueArray(
      Gen.tuple(name, Gen.bytes(maxLength: 40)), minLength: 1, maxLength: 5, by: { $0.0 })
    let stamp = Gen.int64(in: -100_000_000...5_000_000_000).map {
      Date(timeIntervalSince1970: Double($0))
    }
    let folder = FileManager.default.temporaryDirectory.appending(
      path: "zip-property-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appending(path: "a.zip")
    try checkProperty(Gen.tuple(entries, stamp)) { cx, input in
      let zip = try ZipWriter(writingTo: url, modified: input.1)
      for (name, data) in input.0 { try zip.add(name, contents: data) }
      try zip.finish()
      let process = Process()
      process.executableURL = URL(filePath: Self.unzip)
      process.arguments = ["-tq", url.path(percentEncoded: false)]
      let pipe = Pipe()
      process.standardOutput = pipe
      process.standardError = pipe
      try process.run()
      process.waitUntilExit()
      let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
      try cx.assert(
        process.terminationStatus == 0, "unzip -t failed for \(input.0.map(\.0)): \(output)")
    }
  }
}
