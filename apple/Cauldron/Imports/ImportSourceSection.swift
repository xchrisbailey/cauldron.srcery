import Bedrock
import CauldronImports
import CauldronKit
import SwiftUI

/// The top of the editor for a draft from Distill (`Source` and the review line in the web
/// app's distill route): a warning when the on-device model read it, a line to check the
/// highlighted fields, where it came from, and the recipe already saved from the same link.
struct ImportSourceSection: View {
  let draft: RecipeDraft
  let imported: ImportedFrom
  let duplicate: ImportReview.Duplicate?
  let onOpenDuplicate: () -> Void

  private var link: URL? {
    let address = draft.sourceURL.trimmingCharacters(in: .whitespacesAndNewlines)
    return address.isEmpty ? nil : URL(string: address)
  }

  /// The site and the author, as the web app joined them.
  private var byline: String {
    [imported.siteName, imported.author].compactMap { $0 }.filter { !$0.isEmpty }
      .joined(separator: " · ")
  }

  var body: some View {
    Section {
      if imported.rough {
        Label {
          Text(verbatim: Copy.importNative.rough.text)
            .bedrockType(.callout)
            .fixedSize(horizontal: false, vertical: true)
        } icon: {
          Image(systemName: "exclamationmark.triangle")
        }
        .foregroundStyle(Brand.Colors.warningText)
        .padding(Space.s2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
          RoundedRectangle(cornerRadius: Radius.md)
            .fill(Brand.Colors.warningSubtle)
            .stroke(Brand.Colors.warning, lineWidth: 1)
        }
      }
      if draft.needsReview {
        Text(verbatim: Copy.imports.review.text)
          .bedrockType(.callout)
          .foregroundStyle(Brand.Colors.textMuted)
      }
      VStack(alignment: .leading, spacing: Space.s1) {
        Text(verbatim: Copy.imports.source.text)
          .bedrockType(.callout)
          .foregroundStyle(Brand.Colors.textMuted)
        if let link {
          Link(destination: link) {
            Text(verbatim: draft.sourceURL).bedrockType(.body).multilineTextAlignment(.leading)
          }
          .tint(Brand.Colors.primary)
        } else {
          Text(verbatim: Copy.imports.pasted.text).bedrockType(.body)
        }
        if !byline.isEmpty {
          Text(verbatim: byline).bedrockType(.callout).foregroundStyle(Brand.Colors.textMuted)
        }
      }
      if let duplicate {
        VStack(alignment: .leading, spacing: Space.s2) {
          Text(
            verbatim:
              Copy.display.duplicateWarning(
                Copy.imports.duplicate(duplicate.title).text,
                saveAnyway: Copy.imports.saveAnyway.text
              ).text
          )
          .bedrockType(.callout)
          .foregroundStyle(Brand.Colors.warningText)
          .fixedSize(horizontal: false, vertical: true)
          Button(action: onOpenDuplicate) {
            Text(verbatim: Copy.imports.openDuplicate.text)
              .frame(minWidth: 44, minHeight: 44, alignment: .leading)
              .contentShape(.rect)
          }
          .buttonStyle(.borderless)
          .bedrockType(.callout)
          .tint(Brand.Colors.primary)
        }
        .padding(Space.s2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
          RoundedRectangle(cornerRadius: Radius.md)
            .fill(Brand.Colors.warningSubtle)
            .stroke(Brand.Colors.warning, lineWidth: 1)
        }
      }
    }
    .listRowBackground(Brand.Colors.bgSurface)
  }
}
