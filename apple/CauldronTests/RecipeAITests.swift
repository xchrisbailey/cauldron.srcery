import CauldronKit
import Foundation
import SwiftData
import SwiftUI
import Synchronization
import Testing

@testable import Cauldron
@testable import CauldronImports

/// Answers requests from a list, in order, and keeps what it was sent.
final class ScriptedTransport: AITransport {
  enum Reply {
    case status(Int, String)
    case offline
  }

  private let replies: Mutex<[Reply]>
  private let seen = Mutex<[URLRequest]>([])

  init(_ replies: [Reply]) {
    self.replies = Mutex(replies)
  }

  var requests: [URLRequest] { seen.withLock { $0 } }

  func send(_ request: URLRequest) async throws -> (status: Int, body: Data) {
    seen.withLock { $0.append(request) }
    let reply = replies.withLock { $0.isEmpty ? Reply.offline : $0.removeFirst() }
    switch reply {
    case .status(let status, let body): return (status, Data(body.utf8))
    case .offline: throw URLError(.notConnectedToInternet)
    }
  }
}

/// A Gemini response whose answer is `json`.
func answer(_ json: String) -> String {
  let body: [String: Any] = [
    "candidates": [["content": ["parts": [["text": json]]], "finishReason": "STOP"]],
    "usageMetadata": ["promptTokenCount": 10, "candidatesTokenCount": 5],
  ]
  return String(decoding: try! JSONSerialization.data(withJSONObject: body), as: UTF8.self)
}

private let recipeJSON =
  #"{"recipe":"found","title":"Fried eggs","description":null,"servings":1,"prepMinutes":null,"cookMinutes":3,"totalMinutes":null,"ingredients":[{"line":"2 eggs","section":null,"unsure":false}],"steps":[{"text":"Fry them.","section":null,"unsure":false}],"tags":[],"notes":null,"unsure":[]}"#

/// An on-device model that always reads the same recipe.
private struct StubOnDevice: RecipeAI {
  func extract(_ input: ExtractInput) async throws(RecipeAIError) -> Extraction {
    Extraction(outcome: .found, recipe: ExtractedRecipe(title: "From the device"), usage: nil)
  }

  func estimateMacros(_ input: MacroEstimateInput) async throws(RecipeAIError) -> Macros {
    throw .unreachable
  }
}

@MainActor
func service(
  key: String? = "test-key", _ replies: [ScriptedTransport.Reply], onDevice: Bool = false
) -> (RecipeAIService, ScriptedTransport, MemoryKeyStore) {
  let keys = MemoryKeyStore(key)
  let transport = ScriptedTransport(replies)
  let ai = RecipeAIService(
    keys: keys,
    client: CloudRecipeAI(provider: .gemini, keys: keys, transport: transport) { "gemini-test" },
    onDevice: onDevice ? StubOnDevice() : nil)
  return (ai, transport, keys)
}

@MainActor
@Suite("Gemini client")
struct GeminiClientTests {
  @Test func aRequestCarriesTheKeyInAHeaderAndNowhereElse() async throws {
    let (ai, transport, _) = service([.status(200, answer(recipeJSON))])
    let extraction = try await ai.extract(ExtractInput(text: "2 eggs. Fry them.", kind: .text))
    #expect(extraction.recipe.title == "Fried eggs")
    #expect(extraction.usage == AIUsage(model: "gemini-test", inputTokens: 10, outputTokens: 5))
    #expect(!extraction.rough)

    let request = try #require(transport.requests.first)
    #expect(request.httpMethod == "POST")
    #expect(request.value(forHTTPHeaderField: "x-goog-api-key") == "test-key")
    #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
    let url = try #require(request.url)
    #expect(url.absoluteString.hasSuffix("/models/gemini-test:generateContent"))
    #expect(!url.absoluteString.contains("test-key"))
    let body = String(decoding: try #require(request.httpBody), as: UTF8.self)
    #expect(body.contains("2 eggs. Fry them."))
    #expect(!body.contains("test-key"))
  }

  @Test func withoutAKeyNothingIsSent() async {
    let (ai, transport, _) = service(key: nil, [.status(200, answer(recipeJSON))])
    #expect(ai.status == .missingKey)
    await #expect(throws: RecipeAIError.missingKey) {
      try await ai.extract(ExtractInput(text: "x", kind: .text))
    }
    #expect(transport.requests.isEmpty)
  }

  @Test func theModelCanBeChangedInSettings() throws {
    let defaults = try #require(UserDefaults(suiteName: "RecipeAITests.model"))
    defaults.removePersistentDomain(forName: "RecipeAITests.model")
    #expect(RecipeAIService.chosenModel(for: .gemini, defaults) == "gemini-3.5-flash-lite")
    defaults.set("  gemini-3.5-pro ", forKey: RecipeAIService.modelDefaultsKey(for: .gemini))
    #expect(RecipeAIService.chosenModel(for: .gemini, defaults) == "gemini-3.5-pro")
    defaults.set("   ", forKey: RecipeAIService.modelDefaultsKey(for: .gemini))
    #expect(RecipeAIService.chosenModel(for: .gemini, defaults) == "gemini-3.5-flash-lite")
  }
}

@MainActor
@Suite("AI service")
struct RecipeAIServiceTests {
  private let input = ExtractInput(text: "2 eggs. Fry them.", kind: .text)

  @Test func offlineTheDeviceReadsTheRecipeAndItIsMarkedRough() async throws {
    let (ai, _, _) = service([.offline], onDevice: true)
    let extraction = try await ai.extract(input)
    #expect(extraction.recipe.title == "From the device")
    #expect(extraction.rough)
    // Being offline says nothing lasting about the key.
    #expect(ai.status == .ready)
  }

  @Test func aSpentQuotaFallsBackAndLeavesALineThatStays() async throws {
    let (ai, _, _) = service(
      [.status(429, "{}"), .status(200, answer(recipeJSON))], onDevice: true)
    let rough = try await ai.extract(input)
    #expect(rough.rough)
    #expect(ai.status == .rateLimited)
    // It clears itself the next time Gemini answers.
    let fine = try await ai.extract(input)
    #expect(!fine.rough)
    #expect(ai.status == .ready)
  }

  @Test func aRefusedKeyShowsAsInvalid() async {
    let (ai, _, _) = service([.status(403, "{}")])
    await #expect(throws: RecipeAIError.invalidKey) { try await ai.extract(input) }
    #expect(ai.status == .invalidKey)
  }

  @Test func aBadAnswerIsAFailureWithNoFallback() async {
    let (ai, _, _) = service([.status(200, answer(#"{"nope":1}"#))], onDevice: true)
    await #expect(throws: RecipeAIError.failed(detail: "bad output")) {
      try await ai.extract(input)
    }
    #expect(ai.status == .ready)
  }

  @Test func savingAndRemovingTheKeyMovesTheStatus() {
    let (ai, _, keys) = service(key: nil, [])
    #expect(!ai.hasKey && ai.status == .missingKey)
    #expect(ai.saveKey("  abc123 \n"))
    #expect(keys.key() == "abc123")
    #expect(ai.hasKey && ai.status == .ready)
    #expect(ai.removeKey())
    #expect(keys.key() == nil)
    #expect(!ai.hasKey && ai.status == .missingKey)
  }

  @Test func aKeyThatArrivesFromAnotherDeviceIsNoticed() {
    let (ai, _, keys) = service(key: nil, [])
    #expect(!ai.hasKey && ai.status == .missingKey)
    // iCloud Keychain puts it there without telling the app.
    #expect(throws: Never.self) { try keys.setKey("from-the-iphone") }
    ai.refreshKey()
    #expect(ai.hasKey && ai.status == .ready)
    #expect(throws: Never.self) { try keys.setKey(nil) }
    ai.refreshKey()
    #expect(!ai.hasKey && ai.status == .missingKey)
  }

  @Test func aCancelledRequestIsntMistakenForBeingOffline() async {
    let (ai, _, _) = service([.offline], onDevice: true)
    let input = input
    let task = Task { @MainActor () -> RecipeAIError? in
      // Cancelled before it starts, as closing the sheet that asked would do.
      withUnsafeCurrentTask { $0?.cancel() }
      do throws(RecipeAIError) {
        _ = try await ai.extract(input)
        return nil
      } catch {
        return error
      }
    }
    #expect(await task.value == .cancelled)
  }

  @Test func aKeychainThatRefusesIsReported() {
    let keys = MemoryKeyStore(nil, failsToSave: true)
    let ai = RecipeAIService(
      keys: keys,
      client: CloudRecipeAI(provider: .gemini, keys: keys, transport: NoTransport()) { "m" },
      onDevice: nil)
    #expect(!ai.saveKey("abc"))
    #expect(ai.keyNotSaved)
    #expect(!ai.hasKey)
  }
}

@MainActor
@Suite("AI settings")
struct AISettingsTests {
  @Test func everyStatusHasItsOwnLine() {
    let statuses: [RecipeAIStatus] = [
      .ready, .missingKey, .invalidKey, .rateLimited, .noCredit, .invalidModel,
    ]
    #expect(Set(statuses.map { $0.message(for: .gemini).text }).count == 6)
    #expect(statuses.allSatisfy { $0.message(for: .gemini).tone == .plain })
    #expect(
      statuses.filter(\.needsAttention) == [
        .missingKey, .invalidKey, .rateLimited, .noCredit, .invalidModel,
      ])
  }

  @Test func theSectionRendersWithAndWithoutAKeyInBothAppearances() throws {
    let container = try CauldronStore.container(.inMemory)
    for key in [nil, "abc"] as [String?] {
      for scheme in [ColorScheme.light, .dark] {
        let view = Form { AIQuotaSection() }
          .environment(RecipeAIService.offline(key: key))
          .modelContainer(container)
          .environment(\.colorScheme, scheme)
          .frame(width: 390, height: 700)
        #expect(ImageRenderer(content: view).cgImage != nil)
      }
    }
  }
}
