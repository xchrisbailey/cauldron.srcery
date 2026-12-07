import Bedrock
import CauldronKit
import SwiftUI

/// A recipe in the library: photo, title, time and tags, and the per-serving macro line.
struct RecipeCardView: View {
  let recipe: RecipeRecord
  /// Whether it's the recipe open beside the list.
  var selected = false
  /// Why a close match was found ("Matched chicken"); nil for an exact match.
  var reason: String?

  var body: some View {
    let card = RecipeCardInfo(recipe)
    HStack(spacing: Space.s3) {
      // A recipe with no photo has no tile: its text takes the whole card.
      if card.hasPhoto {
        RecipePhotoView(photo: recipe.photo)
          .frame(width: 72, height: 72)
          .clipShape(RoundedRectangle(cornerRadius: Radius.md))
      }
      VStack(alignment: .leading, spacing: Space.s2) {
        Text(verbatim: card.title)
          .bedrockType(.title3)
          .lineLimit(2)
        if let reason {
          MatchReasonLine(text: reason)
        }
        FlowLayout(spacing: Space.s2) {
          if let time = card.time {
            Text(verbatim: time)
              .bedrockType(.code)
              .foregroundStyle(Brand.Colors.textMuted)
          }
          ForEach(card.tags, id: \.self) { TagChipView(tag: $0) }
        }
        if let macros = card.macros {
          Text(verbatim: macros.text)
            .bedrockType(.code)
            .foregroundStyle(Brand.Colors.textMuted)
            .accessibilityLabel(Text(verbatim: macros.label))
        }
      }
      Spacer(minLength: 0)
    }
    .padding(Space.s2)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background {
      RoundedRectangle(cornerRadius: Radius.md)
        .fill(Brand.Colors.bgSurface)
        .stroke(selected ? Brand.Colors.primary : Brand.Colors.border, lineWidth: selected ? 2 : 1)
    }
    .contentShape(RoundedRectangle(cornerRadius: Radius.md))
  }
}

/// A tag pill, in Bedrock's tag ramps: clay for meals, teal for diets, plain for the rest.
struct TagChipView: View {
  let tag: TagChip

  var body: some View {
    Text(verbatim: tag.name)
      .bedrockType(.caption)
      .lineLimit(1)
      .foregroundStyle(ink)
      .padding(.horizontal, Space.s2)
      .padding(.vertical, Space.s1)
      .background(wash, in: Capsule())
  }

  private var wash: Color {
    switch tag.kind {
    case .meal: Brand.Tags.mealFill
    case .diet: Brand.Tags.dietFill
    default: Brand.Colors.bgSubtle
    }
  }

  private var ink: Color {
    switch tag.kind {
    case .meal: Brand.Tags.mealText
    case .diet: Brand.Tags.dietText
    default: Brand.Colors.textMuted
    }
  }
}
