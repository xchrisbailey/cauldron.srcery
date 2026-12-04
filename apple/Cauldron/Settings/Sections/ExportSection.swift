import Bedrock
import CauldronKit
import SwiftData
import SwiftUI

/// The Export section for Settings: one action that writes the JSON file and the photos zip,
/// then offers them through the share sheet, which includes Save to Files. It reads the
/// container from the environment, so Settings only has to host it in a `Form` or `List`.
struct ExportSection: View {
  @Environment(\.modelContext) private var modelContext
  @State private var controller = ExportController()

  var body: some View {
    Section {
      switch controller.phase {
      case .idle:
        exportButton
      case .working(let progress):
        ProgressView(value: progress.fraction) {
          Text(Copy.export.working.text)
            .bedrockType(.callout)
        }
      case .ready(let result):
        exportButton
        Text(Copy.export.ready(recipes: result.recipeCount, photos: result.photoCount).text)
          .bedrockType(.callout)
          .foregroundStyle(Brand.Colors.textMuted)
        if result.skipped > 0 {
          Text(Copy.export.skipped(result.skipped).text)
            .bedrockType(.callout)
            .foregroundStyle(Brand.Colors.textMuted)
        }
        ShareLink(items: result.urls) {
          Label(Copy.export.share.text, systemImage: "square.and.arrow.up")
        }
        .bedrockType(.body)
      case .failed:
        Label(Copy.export.failed.text, systemImage: "exclamationmark.triangle")
          .bedrockType(.body)
          .foregroundStyle(Brand.Colors.dangerText)
        exportButton
      }
    } header: {
      Text(Copy.export.title.text)
        .bedrockType(.caption)
    } footer: {
      Text(Copy.export.explanation.text)
        .bedrockType(.caption)
    }
    .brandFormRows()
  }

  private var exportButton: some View {
    Button(Copy.export.action.text) {
      Task { await controller.start(modelContext) }
    }
    .bedrockType(.body)
    .disabled(controller.isWorking)
  }
}

#if DEBUG
  #Preview {
    if let container = try? CauldronStore.container(.inMemory) {
      Form { ExportSection() }
        .modelContainer(container)
    }
  }
#endif
