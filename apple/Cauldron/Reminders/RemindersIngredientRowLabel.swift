import Bedrock
import CauldronKit
import SwiftUI

/// One ingredient row label inside the Reminders checklist, rendering the formatted measure in
/// Geist Mono beside the item text, note, and optional tag.
struct RemindersIngredientRowLabel: View {
  let preview: ReminderIngredientPreview
  @ScaledMetric(relativeTo: TypeStyle.code.textStyle) private var quantitySize: CGFloat = TypeStyle
    .code.size

  var body: some View {
    Text(attributed)
      .bedrockType(.body)
      .multilineTextAlignment(.leading)
      .frame(maxWidth: .infinity, alignment: .leading)
      .fixedSize(horizontal: false, vertical: true)
      .accessibilityLabel(Text(verbatim: spoken))
  }

  private var attributed: AttributedString {
    var result = AttributedString()
    if let measure = preview.measure {
      var measureText = AttributedString(measure)
      measureText.font = .brand(.code, size: quantitySize)
      result += measureText
      result += AttributedString("\u{2002}")
    }
    result += AttributedString(preview.itemText)
    if let note = preview.note {
      var noteText = AttributedString(
        Copy.display.commaSeparated("", note).text
      )
      noteText.foregroundColor = Brand.Colors.textMuted
      result += noteText
    }
    if preview.optional {
      var optionalText = AttributedString(
        Copy.display.withSuffix(
          "", suffix: Copy.display.parenthesized(Copy.recipeView.optional.text).text
        )
        .text
      )
      optionalText.foregroundColor = Brand.Colors.textMuted
      result += optionalText
    }
    return result
  }

  private var spoken: String {
    var parts: [String] = []
    if let measure = preview.measure {
      parts.append(measure)
    }
    parts.append(Copy.display.commaSeparated(preview.itemText, preview.note).text)
    if preview.optional {
      parts.append(Copy.display.parenthesized(Copy.recipeView.optional.text).text)
    }
    return parts.joined(separator: " ")
  }
}
