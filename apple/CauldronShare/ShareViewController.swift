import Bedrock
import CauldronImports
import CauldronKit
import SwiftUI

#if os(iOS)
  import UIKit
  typealias PlatformViewController = UIViewController
  typealias PlatformHostingController = UIHostingController
#else
  import AppKit
  typealias PlatformViewController = NSViewController
  typealias PlatformHostingController = NSHostingController
#endif

/// The share sheet's Cauldron entry. It reads the first link and any text it was given, runs the
/// import and shows the recipe it found. Save leaves the finished recipe in the App Group's
/// inbox for the app to put in the recipe box. Continuation retains unfinished work without
/// opening the store. On Mac it requests the containing app through NSWorkspace before
/// completing; on iPhone it asks the cook to open Cauldron manually.
///
/// The sheet closes only after what it is leaving is written. How the item is chosen is
/// `SharedItemReader`; what the sheet does is `ShareSheetModel`, and how it looks is
/// `ShareSheetView`.
final class ShareViewController: PlatformViewController {
  private var loadTask: Task<Void, Never>?

  #if os(macOS)
    override func loadView() {
      let size = ShareSheetView.popoverSize
      view = NSView(frame: NSRect(origin: .zero, size: size))
      // The popover takes its size from this, so it is the same for every state.
      preferredContentSize = size
    }
  #endif

  override func viewDidLoad() {
    super.viewDidLoad()
    loadTask = Task { @MainActor [weak self] in
      let items = self?.extensionContext?.inputItems as? [NSExtensionItem] ?? []
      let item = await SharedItemReader.read(items)
      guard !Task.isCancelled, let self else { return }
      guard let item else {
        show(ShareConfirmation(outcome: .failed(Copy.importNative.nothingToSend.text)))
        try? await Task.sleep(for: .seconds(1.6))
        guard !Task.isCancelled else { return }
        extensionContext?.completeRequest(returningItems: nil)
        return
      }
      show(
        ShareSheetView(
          model: ShareSheetModel.live(item: item) { [weak self] closing in
            self?.close(closing)
          }))
    }
  }

  #if os(iOS)
    override func viewWillDisappear(_ animated: Bool) {
      super.viewWillDisappear(animated)
      loadTask?.cancel()
    }
  #else
    override func viewWillDisappear() {
      super.viewWillDisappear()
      loadTask?.cancel()
    }
  #endif

  isolated deinit {
    loadTask?.cancel()
  }

  private func close(_ closing: ShareSheetModel.Closing) {
    switch closing {
    case .done:
      extensionContext?.completeRequest(returningItems: nil)
    case .cancelled:
      extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
    }
  }

  private func show(_ content: some View) {
    let host = PlatformHostingController(
      rootView: content.bedrockFontSet(ShareFonts.fontSet).tint(Colors.primary))
    addChild(host)
    host.view.frame = view.bounds
    #if os(iOS)
      host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    #else
      host.view.autoresizingMask = [.width, .height]
    #endif
    view.addSubview(host.view)
    #if os(iOS)
      host.didMove(toParent: self)
    #endif
  }
}
