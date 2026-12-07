import Bedrock
import CauldronImports
import CauldronKit
import SwiftData
import SwiftUI

/// Settings' section for the AI: which provider, its key and model, a line that says how things
/// stand, how many macro estimates wait, and the estimate for every recipe without macros. A
/// missing or refused key and a spent quota show here as a line that stays, never as an alert.
struct AIQuotaSection: View {
  @Environment(RecipeAIService.self) private var ai
  @Environment(\.modelContext) private var context
  @State private var draft = ""
  @State private var helping: AIProvider?

  var body: some View {
    Section {
      Picker(
        selection: Binding(
          get: { ai.provider },
          set: { provider in
            // The key being typed belongs to the provider it was typed for.
            draft = ""
            // Estimates that waited on the last provider may run on this one.
            AIQueueRunner.switchProvider(to: provider, in: context, ai: ai)
          })
      ) {
        ForEach(AIProvider.allCases, id: \.self) { provider in
          Text(verbatim: provider.displayName)
            .bedrockType(.body)
            .tag(provider)
        }
      } label: {
        Text(verbatim: Copy.settings.ai.providerLabel.text)
          .bedrockType(.body)
      }
      .listRowBackground(Brand.Colors.bgSurface)
      AIStatusLine(status: ai.status)
        .listRowBackground(Brand.Colors.bgSurface)
      #if DEBUG
        // Debug builds only: why the last answer couldn't be used, to tell a bug from a bad answer.
        if let failure = ai.lastFailure {
          Text(verbatim: failure)
            .bedrockType(.code)
            .foregroundStyle(Brand.Colors.dangerText)
            .listRowBackground(Brand.Colors.bgSurface)
        }
      #endif
      AIEstimateRows(ai: ai)
      SecureField(
        text: $draft,
        prompt: Text(
          verbatim: ai.hasKey
            ? Copy.settings.ai.keySaved.text : Copy.settings.ai.keyPlaceholder.text)
      ) {
        Text(verbatim: Copy.settings.ai.keyLabel(ai.provider).text)
          .bedrockType(.body)
      }
      .bedrockType(.body)
      .autocorrectionDisabled()
      .listRowBackground(Brand.Colors.bgSurface)
      Button {
        helping = ai.provider
      } label: {
        Label {
          Text(verbatim: Copy.settings.ai.keyHelp.text)
        } icon: {
          Image(systemName: "questionmark.circle")
        }
      }
      .bedrockType(.callout)
      .listRowBackground(Brand.Colors.bgSurface)
      if ai.keyNotSaved {
        Text(verbatim: Copy.settings.ai.keyNotSaved.text)
          .bedrockType(.callout)
          .foregroundStyle(Brand.Colors.dangerText)
          .listRowBackground(Brand.Colors.bgSurface)
      }
      Button {
        // Whatever was waiting for a key runs once it is saved.
        guard AIQueueRunner.saveKey(draft, in: context, ai: ai) != nil else { return }
        draft = ""
      } label: {
        Text(verbatim: Copy.settings.ai.saveKey.text)
          .bedrockType(.body)
      }
      .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      .listRowBackground(Brand.Colors.bgSurface)
      if ai.hasKey {
        Button(role: .destructive) {
          ai.removeKey()
        } label: {
          Text(verbatim: Copy.settings.ai.removeKey.text)
            .bedrockType(.body)
        }
        .listRowBackground(Brand.Colors.bgSurface)
      }
      AIModelField(provider: ai.provider)
        .id(ai.provider)
        .listRowBackground(Brand.Colors.bgSurface)
    } header: {
      Text(verbatim: Copy.settings.ai.title.text)
        .bedrockType(.caption)
    } footer: {
      VStack(alignment: .leading, spacing: Space.s1) {
        Text(verbatim: Copy.settings.ai.modelHint(ai.provider.defaultModel).text)
        Text(verbatim: Copy.settings.ai.hint(ai.provider).text)
      }
      .bedrockType(.caption)
    }
    .sheet(item: $helping) { provider in
      AIKeyHelpSheet(provider: provider)
    }
  }
}

/// How many macro estimates wait, and the estimate for every recipe without macros. A view of
/// its own so typing a key doesn't count the recipes again.
private struct AIEstimateRows: View {
  let ai: RecipeAIService
  @Environment(\.modelContext) private var context
  @Environment(\.wording) private var wording
  @Query(AIJobQueue.waitingJobs()) private var waitingJobs: [AIJobRecord]
  @Query private var recipes: [RecipeRecord]

  var body: some View {
    let missing = recipes.count(where: RecipeMacroEstimates.isMissingMacros)
    if !waitingJobs.isEmpty {
      Text(verbatim: Copy.settings.ai.waiting(waitingJobs.count).text)
        .bedrockType(.callout)
        .foregroundStyle(Brand.Colors.textMuted)
        .listRowBackground(Brand.Colors.bgSurface)
    }
    if missing > 0 {
      Button(action: estimateAll) {
        Text(verbatim: Copy.settings.ai.estimateMissing(missing).text(wording))
          .bedrockType(.body)
      }
      .listRowBackground(Brand.Colors.bgSurface)
    } else if !recipes.isEmpty, RecipeMacroEstimates.everyRecipeHasMacros(recipes) {
      Text(verbatim: Copy.settings.ai.nothingMissing.text)
        .bedrockType(.callout)
        .foregroundStyle(Brand.Colors.textMuted)
        .listRowBackground(Brand.Colors.bgSurface)
    }
  }

  private func estimateAll() {
    // Queued in one save before the drain, so the waiting line counts them at once.
    guard RecipeMacroEstimates.requestAllMissing(in: context) > 0 else { return }
    AIQueueRunner.start(in: context, using: ai.estimator)
  }
}

/// The model field for one provider. Its key in `UserDefaults` is fixed when the view is made,
/// so the section makes a new one when the provider changes.
private struct AIModelField: View {
  let provider: AIProvider
  @AppStorage private var model: String

  init(provider: AIProvider) {
    self.provider = provider
    _model = AppStorage(wrappedValue: "", RecipeAIService.modelDefaultsKey(for: provider))
  }

  var body: some View {
    TextField(text: $model, prompt: Text(verbatim: provider.defaultModel)) {
      Text(verbatim: Copy.settings.ai.modelLabel.text)
        .bedrockType(.body)
    }
    .bedrockType(.body)
    .autocorrectionDisabled()
    #if os(iOS)
      .textInputAutocapitalization(.never)
    #endif
  }
}

extension RecipeAIStatus {
  /// What the status line says, naming `provider`.
  func message(for provider: AIProvider) -> CopyString {
    switch self {
    case .ready: Copy.settings.ai.ready(provider)
    case .missingKey: Copy.settings.ai.missingKey(provider)
    case .invalidKey: Copy.settings.ai.invalidKey(provider)
    case .rateLimited: Copy.settings.ai.rateLimited(provider)
    case .noCredit: Copy.settings.ai.noCredit(provider)
    case .invalidModel: Copy.settings.ai.invalidModel(provider)
    }
  }

  var needsAttention: Bool { self != .ready }
}

/// How the AI stands, as one line. It sits in Settings and beside AI actions.
struct AIStatusLine: View {
  @Environment(RecipeAIService.self) private var ai
  let status: RecipeAIStatus

  var body: some View {
    Label {
      Text(verbatim: status.message(for: ai.provider).text)
        .bedrockType(.body)
    } icon: {
      Image(systemName: status.needsAttention ? "exclamationmark.circle" : "sparkles")
        .foregroundStyle(
          status.needsAttention ? Brand.Colors.warningText : Brand.Colors.successText)
    }
    .accessibilityElement(children: .combine)
  }
}
