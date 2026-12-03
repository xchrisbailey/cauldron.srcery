import Bedrock
import CauldronImports
import CauldronKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Import: a link or pasted text in, and the draft opens in the editor to review. One sheet
/// holds all of it, so the editor replaces the form in the same sheet; Cancel in the editor
/// closes the lot and nothing has been stored.
struct ImportSheet: View {
  let model: ImportModel
  var shared: SharedDraftSession? = nil
  /// How many more shared items wait for this one to finish, shown at the foot of the sheet.
  var waiting = 0
  /// Called with the saved recipe, just before the sheet closes.
  var onSaved: (RecipeRecord) -> Void = { _ in }
  /// Opens the recipe the draft duplicates; the sheet is closed by the caller.
  var onOpenDuplicate: (UUID) -> Void = { _ in }
  /// The form opens at a partial height, in the system's Liquid Glass, so the recipe box shows
  /// behind it. The draft's editor needs the room, so it takes the whole height.
  @State private var detent = ImportSheet.partial

  static let partial = PresentationDetent.fraction(0.85)

  private var isReady: Bool {
    if case .ready = model.phase { true } else { false }
  }

  var body: some View {
    Group {
      if case .ready(let review) = model.phase {
        RecipeEditorSheet(
          recipe: nil, importing: review, shared: shared, onSaved: onSaved,
          onOpenDuplicate: onOpenDuplicate)
      } else {
        ImportStartSheet(model: model, shared: shared)
      }
    }
    .safeAreaInset(edge: .bottom, spacing: 0) {
      if waiting > 0 {
        if case .ready = model.phase {} else { SharedWaitingBadge(count: waiting, inSheet: true) }
      }
    }
    .presentationDetents(isReady ? [.large] : [Self.partial, .large], selection: $detent)
    .onChange(of: isReady) { _, ready in
      if ready { detent = .large }
    }
    // Closed any way at all, such as by a swipe: stop what is running.
    .onDisappear { model.discard() }
  }
}

/// "2 more shared": the items from the share sheet that open when this one is done.
struct SharedWaitingBadge: View {
  let count: Int
  /// Inside a sheet, which is glass already, the badge is a plain `bgSubtle` pill.
  var inSheet = false

  var body: some View {
    Text(verbatim: Copy.importNative.moreShared(count).text)
      .bedrockType(.callout)
      .foregroundStyle(Brand.Colors.textMuted)
      .padding(.horizontal, Space.s3)
      .padding(.vertical, Space.s2)
      .background {
        if inSheet { Capsule().fill(Brand.Colors.bgSubtle) }
      }
      .modifier(FloatingGlassUnlessInSheet(inSheet: inSheet))
      .padding(.vertical, Space.s2)
      .frame(maxWidth: .infinity)
      .accessibilityElement(children: .combine)
  }
}

/// Glass for the badge over the page; none inside a sheet, which is glass already.
private struct FloatingGlassUnlessInSheet: ViewModifier {
  let inSheet: Bool

  func body(content: Content) -> some View {
    if inSheet {
      content
    } else {
      content.brandFloatingGlass(in: Capsule())
    }
  }
}

/// The form, the wait and the failure: everything before there is a draft.
struct ImportStartSheet: View {
  @Environment(\.wording) private var wording
  @Bindable var model: ImportModel
  var shared: SharedDraftSession? = nil
  @State private var confirmingDiscard = false
  @State private var discardFailed = false
  @Environment(\.dismiss) private var dismiss
  @Environment(RecipeAIService.self) private var ai: RecipeAIService?
  @FocusState private var focus: Field?
  /// What the photo section's controls switch on. They live here, on the stack, rather than in
  /// the section (see `ImportPhotoSection`).
  @State private var picked: [PhotosPickerItem] = []
  @State private var scanning = false
  @State private var choosingFiles = false

  private enum Field { case link, paste }

  var body: some View {
    // Modifiers that run work hang off the stack, not its content: inside it they crash an
    // `ImageRenderer` on iOS when the render is torn down, which is how the tests draw this.
    NavigationStack {
      content
        .navigationTitle(Copy.imports.title.text(wording))
        #if os(iOS)
          .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button {
              model.discard()
              dismiss()
            } label: {
              Label {
                Text(verbatim: Copy.recipeView.cancel.text)
              } icon: {
                Image(systemName: "xmark")
              }
            }
          }
          if shared != nil {
            ToolbarItem(placement: .destructiveAction) {
              Button(role: .destructive) {
                confirmingDiscard = true
              } label: {
                Label {
                  Text(verbatim: Copy.sharedDrafts.discard.text)
                } icon: {
                  Image(systemName: "trash")
                }
              }
              .confirmationDialog(
                Copy.sharedDrafts.discardConfirm.text, isPresented: $confirmingDiscard,
                titleVisibility: .visible
              ) {
                Button(role: .destructive) {
                  do {
                    try shared?.discard()
                    model.discard()
                    dismiss()
                  } catch { discardFailed = true }
                } label: {
                  Text(verbatim: Copy.sharedDrafts.discard.text)
                }
              }
            }
          }
        }
    }
    .safeAreaInset(edge: .top) {
      if discardFailed {
        Text(verbatim: Copy.sharedRetry.couldntDiscard.text)
          .bedrockType(.callout).foregroundStyle(Brand.Colors.dangerText).padding()
      } else if let shared, shared.retained.recoveryEvidence != nil,
        SharedImportRoute(shared.retained.item) != nil
      {
        Text(verbatim: Copy.sharedRetry.recovered.text)
          .bedrockType(.callout).foregroundStyle(Brand.Colors.textMuted).padding()
      }
    }
    .onChange(of: picked) { _, items in
      guard !items.isEmpty else { return }
      picked = []
      Task {
        let loaded = await Self.images(of: items)
        await model.addPages(loaded.images)
        // Said after the pages are added, which clears the last message.
        if loaded.failed { model.reportPhotoProblem(PhotoError.unreadable.message) }
      }
    }
    #if os(iOS)
      .fullScreenCover(isPresented: $scanning) {
        DocumentScanner(
          onPages: { pages in
            scanning = false
            Task { await model.addPages(pages) }
          },
          // Closing the scanner is the cook's choice, not an error.
          onCancel: { scanning = false },
          onFail: {
            scanning = false
            model.reportPhotoProblem(Copy.importNative.scannerStopped)
          }
        )
        .ignoresSafeArea()
      }
    #endif
    #if os(macOS)
      .fileImporter(
        isPresented: $choosingFiles, allowedContentTypes: [.image], allowsMultipleSelection: true
      ) { result in
        if case .success(let urls) = result { addFiles(urls) }
      }
      .dropDestination(for: URL.self) { urls, _ in
        guard model.phase == .editing else { return false }
        let files = urls.filter(\.isFileURL)
        guard !files.isEmpty else { return false }
        addFiles(files)
        return true
      }
    #endif
    #if os(macOS)
      .frame(minWidth: 480, idealWidth: 540, minHeight: 520, idealHeight: 620)
    #endif
  }

  /// The bytes of what was picked from the library, and whether any of it couldn't be loaded.
  private static func images(of items: [PhotosPickerItem]) async -> (images: [Data], failed: Bool) {
    var images: [Data] = []
    var failed = false
    for item in items {
      if let data = try? await item.loadTransferable(type: Data.self) {
        images.append(data)
      } else {
        failed = true
      }
    }
    return (images, failed)
  }

  #if os(macOS)
    private func addFiles(_ urls: [URL]) {
      Task {
        let read = await ImageFiles.read(urls)
        await model.addPages(read.images)
        // Said after the pages are added, which clears the last message.
        if let problem = read.problem { model.reportPhotoProblem(problem.message) }
      }
    }
  #endif

  @ViewBuilder
  private var content: some View {
    switch model.phase {
    case .editing, .ready: form
    case .working: working
    case .failed(let notice): failed(notice)
    }
  }

  // MARK: The form

  private var form: some View {
    List {
      if let ai, ai.status.needsAttention {
        Section {
          AIStatusLine(status: ai.status)
            .bedrockType(.callout)
            .foregroundStyle(Brand.Colors.textMuted)
        }
        .listRowBackground(Brand.Colors.bgSurface)
      }

      Section {
        if let kept = model.pastingFor {
          Text(verbatim: Copy.importNative.pastingFor(kept).text)
            .bedrockType(.callout)
            .foregroundStyle(Brand.Colors.textMuted)
            .fixedSize(horizontal: false, vertical: true)
        }
        VStack(alignment: .leading, spacing: Space.s1) {
          Text(verbatim: Copy.imports.link.text)
            .bedrockType(.callout)
            .foregroundStyle(Brand.Colors.textMuted)
          TextField(
            "", text: $model.link, prompt: Text(verbatim: Copy.imports.linkPlaceholder.text)
          )
          .textFieldStyle(.plain)
          .bedrockType(.body)
          .focused($focus, equals: .link)
          .autocorrectionDisabled()
          #if os(iOS)
            .keyboardType(.URL)
            .textInputAutocapitalization(.never)
          #endif
          .onSubmit { model.start() }
          .disabled(model.pagesAreOn)
          .accessibilityLabel(Text(verbatim: Copy.imports.link.text))
          if let error = model.linkError {
            Text(verbatim: error.text).bedrockType(.callout).foregroundStyle(
              Brand.Colors.dangerText)
          }
        }
      } footer: {
        Text(verbatim: Copy.imports.linkHint.text)
      }
      .listRowBackground(Brand.Colors.bgSurface)

      Section {
        TextField(
          "", text: $model.text, prompt: Text(verbatim: Copy.imports.pastePlaceholder.text),
          axis: .vertical
        )
        .lineLimit(6...)
        .textFieldStyle(.plain)
        .bedrockType(.body)
        .focused($focus, equals: .paste)
        .disabled(model.pasteIsOff || model.pagesAreOn)
        .opacity(model.pasteIsOff || model.pagesAreOn ? 0.4 : 1)
        .accessibilityLabel(Text(verbatim: Copy.imports.orPaste.text))
      } header: {
        Text(verbatim: Copy.imports.orPaste.text)
      } footer: {
        Text(verbatim: Copy.imports.pasteHint.text)
      }
      .listRowBackground(Brand.Colors.bgSurface)

      ImportPhotoSection(
        model: model, picked: $picked, scanning: $scanning, choosingFiles: $choosingFiles)

      Section {
        if model.stopped {
          Text(verbatim: Copy.imports.stopped.text)
            .bedrockType(.callout)
            .foregroundStyle(Brand.Colors.textMuted)
        }
        Button {
          model.start()
        } label: {
          Label {
            Text(verbatim: Copy.imports.distill.text(wording))
          } icon: {
            Image(systemName: "sparkles")
          }
        }
        .buttonStyle(RecipeActionButtonStyle(.primary))
        .disabled(!model.canStart)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets())
      }
      .listRowBackground(Brand.Colors.bgSurface)

      #if DEBUG
        ImportLiveChecksSection(model: model)
      #endif
    }
    #if os(iOS)
      .listStyle(.insetGrouped)
    #else
      .listStyle(.inset)
    #endif
    .scrollContentBackground(.hidden)
    .sheetCanvas()
    .foregroundStyle(Brand.Colors.text)
    .defaultFocus($focus, model.pastingFor == nil && !model.prefersPaste ? .link : .paste)
  }

  // MARK: Working and failed

  private var working: some View {
    ScrollView {
      VStack(spacing: Space.s5) {
        ProgressView()
        if let reading = model.reading {
          Text(verbatim: Copy.importNative.readingPages.text)
            .bedrockType(.body)
            .foregroundStyle(Brand.Colors.textMuted)
          Text(verbatim: Copy.importNative.pageOf(reading.page, reading.of).text)
            .bedrockType(.code)
            .foregroundStyle(Brand.Colors.textMuted)
        } else {
          Text(verbatim: Copy.imports.distilling.text(wording))
            .bedrockType(.body)
            .foregroundStyle(Brand.Colors.textMuted)
        }
        Button {
          model.stop()
        } label: {
          Text(verbatim: Copy.imports.stop.text)
        }
        .buttonStyle(RecipeActionButtonStyle())
        .frame(maxWidth: 240)
      }
      .padding(Space.s6)
      .frame(maxWidth: .infinity)
    }
    .scrollBounceBehavior(.basedOnSize)
    .sheetCanvas()
    .accessibilityElement(children: .contain)
  }

  private func failed(_ notice: ImportFailureNotice) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Space.s4) {
        if let ai, ai.status.needsAttention {
          AIStatusLine(status: ai.status)
            .bedrockType(.callout)
            .foregroundStyle(Brand.Colors.textMuted)
        }
        Text(verbatim: notice.message.text)
          .bedrockType(.body)
          .foregroundStyle(Brand.Colors.dangerText)
          .fixedSize(horizontal: false, vertical: true)
        VStack(spacing: Space.s2) {
          if notice.canRetry {
            Button {
              model.retry()
            } label: {
              Text(verbatim: Copy.imports.tryAgain.text)
            }
            .buttonStyle(RecipeActionButtonStyle(notice.canPaste ? .secondary : .primary))
          }
          if notice.canChangePhotos {
            Button {
              model.changePhotos()
            } label: {
              Text(verbatim: Copy.imports.tryAgain.text)
            }
            .buttonStyle(RecipeActionButtonStyle(.secondary))
          }
          if notice.canPaste {
            Button {
              model.pasteInstead()
            } label: {
              Text(verbatim: Copy.imports.pasteInstead.text)
            }
            .buttonStyle(RecipeActionButtonStyle(.primary))
          }
          Button {
            model.another()
          } label: {
            Text(verbatim: Copy.imports.another.text(wording))
          }
          .buttonStyle(RecipeActionButtonStyle())
        }
        .frame(maxWidth: 320)
      }
      .padding(Space.s6)
      .frame(maxWidth: .infinity, alignment: .topLeading)
    }
    .scrollBounceBehavior(.basedOnSize)
    .sheetCanvas()
  }
}
