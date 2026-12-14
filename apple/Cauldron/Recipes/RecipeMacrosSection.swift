import Bedrock
import CauldronImports
import CauldronKit
import SwiftUI

/// A recipe's per-serving macros at the foot of its page, marked when they are an estimate,
/// with Estimate macros when some are missing. Shows nothing for a recipe with no numbers and
/// nothing to estimate from.
struct RecipeMacrosSection: View {
  let recipe: RecipeRecord
  @Environment(RecipeAIService.self) private var ai: RecipeAIService?
  #if os(iOS)
    @Environment(\.macroMajor) private var macroMajor: MacroMajorLauncher
  #endif

  var body: some View {
    let line = macroLine(recipe.macros)
    let offersEstimate = ai != nil && RecipeMacroEstimates.state(of: recipe) != .hidden
    if line != nil || offersEstimate {
      VStack(alignment: .leading, spacing: Space.s2) {
        Text(verbatim: Copy.editor.macros.text)
          .bedrockType(.callout)
          .foregroundStyle(Brand.Colors.textMuted)
          .accessibilityAddTraits(.isHeader)
          // The line below says "Per serving" itself, so this isn't read twice.
          .accessibilityHidden(line != nil)
        if let line {
          HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
            Text(verbatim: line.text)
              .bedrockType(.code)
              .accessibilityLabel(Text(verbatim: line.label))
            if recipe.macrosSource == .estimated {
              Text(verbatim: Copy.recipeView.macrosEstimated.text)
                .bedrockType(.caption)
                .foregroundStyle(Brand.Colors.textMuted)
                .padding(.horizontal, Space.s2)
                .padding(.vertical, Space.s1)
                .background(Brand.Colors.bgSubtle, in: Capsule())
            }
          }
          .accessibilityElement(children: .combine)
        }
        #if os(iOS)
          if macroMajor.offersLogging(recipe) {
            logInMacroMajor()
          }
        #endif
        if offersEstimate, let ai {
          RecipeEstimateControl(recipe: recipe, ai: ai)
        }
      }
      .padding(Space.s3)
      .frame(maxWidth: 640, alignment: .leading)
      .background(Brand.Colors.bgSurface, in: RoundedRectangle(cornerRadius: Radius.md))
      .overlay {
        RoundedRectangle(cornerRadius: Radius.md)
          .strokeBorder(Brand.Colors.border, lineWidth: 1)
      }
    }
  }

  #if os(iOS)
    /// A secondary plate beside the numbers it sends, like Estimate macros. Macro Major confirms
    /// the servings, Meal and Day, so nothing is logged until the cook says so there.
    private func logInMacroMajor() -> some View {
      Button {
        macroMajor.log(recipe)
      } label: {
        Label {
          Text(verbatim: Copy.recipeView.logInMacroMajor.text)
        } icon: {
          Image(systemName: "arrow.up.forward.app")
        }
      }
      .buttonStyle(RecipeActionButtonStyle(.secondary))
      // A plate that fills its width would stretch across a wide window.
      .frame(maxWidth: 320)
    }
  #endif
}

#if DEBUG
  #Preview("Light") {
    let container = RecipePreviewData.container()
    RecipeMacrosSection(recipe: RecipePreviewData.firstRecipe(in: container))
      .environment(RecipeAIService.offline(key: "preview"))
      .environment(\.macroMajor, .installed)
      .modelContainer(container)
      .padding(Space.s5)
      .background(Brand.Colors.bg)
      .bedrockFontSet(.geist)
      .preferredColorScheme(.light)
  }

  #Preview("Dark") {
    let container = RecipePreviewData.container()
    RecipeMacrosSection(recipe: RecipePreviewData.firstRecipe(in: container))
      .environment(RecipeAIService.offline(key: "preview"))
      .environment(\.macroMajor, .installed)
      .modelContainer(container)
      .padding(Space.s5)
      .background(Brand.Colors.bg)
      .bedrockFontSet(.geist)
      .preferredColorScheme(.dark)
  }
#endif
