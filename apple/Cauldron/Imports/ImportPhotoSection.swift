import Bedrock
import CauldronImports
import CauldronKit
import PhotosUI
import SwiftUI

/// The third way into Distill: a photo of the recipe. The cook scans pages (iPhone and iPad),
/// chooses pictures from the library, or on the Mac chooses image files or drops them on the
/// sheet. The pages show here as a strip, and the Distill button below reads them.
///
/// The things that take over the screen or load in the background (the picker's selection, the
/// scanner, the file panel) are presented by `ImportStartSheet`, from the navigation stack itself:
/// a modifier that does work, inside the stack's content, crashes an `ImageRenderer` at teardown.
/// This view only flips the switches.
struct ImportPhotoSection: View {
  @Bindable var model: ImportModel
  @Binding var picked: [PhotosPickerItem]
  @Binding var scanning: Bool
  @Binding var choosingFiles: Bool

  private var room: Int { max(0, ImportModel.pageLimit - model.pages.count) }

  var body: some View {
    Section {
      if !model.pages.isEmpty {
        pageStrip
        Toggle(isOn: $model.keepFirstPage) {
          Text(verbatim: Copy.importNative.keepFirstPage.text)
            .bedrockType(.callout)
        }
        .tint(Brand.Colors.primary)
      }
      FlowLayout(spacing: Space.s4) {
        #if os(iOS)
          Button {
            if let message = ScannerAvailability.current.message {
              model.reportPhotoProblem(message)
            } else {
              model.reportPhotoProblem(nil)
              scanning = true
            }
          } label: {
            Label {
              Text(verbatim: Copy.importNative.scanPages.text)
            } icon: {
              Image(systemName: "doc.viewfinder")
            }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
          }
          .disabled(room == 0)
        #endif
        PhotosPicker(selection: $picked, maxSelectionCount: max(1, room), matching: .images) {
          Label {
            Text(verbatim: Copy.importNative.choosePhotos.text)
          } icon: {
            Image(systemName: "photo.on.rectangle")
          }
          .frame(minWidth: 44, minHeight: 44)
          .contentShape(.rect)
        }
        .disabled(room == 0)
        #if os(macOS)
          Button {
            choosingFiles = true
          } label: {
            Label {
              Text(verbatim: Copy.importNative.chooseFiles.text)
            } icon: {
              Image(systemName: "folder")
            }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
          }
          .disabled(room == 0)
        #endif
      }
      .buttonStyle(.borderless)
      .bedrockType(.callout)
      .tint(Brand.Colors.primary)
      if let message = model.photoMessage {
        Text(verbatim: message.text)
          .bedrockType(.callout)
          .foregroundStyle(Brand.Colors.dangerText)
          .fixedSize(horizontal: false, vertical: true)
      }
    } header: {
      Text(verbatim: Copy.importNative.fromPhoto.text)
    } footer: {
      #if os(macOS)
        Text(verbatim: Copy.importNative.macPhotoHint.text)
      #else
        Text(verbatim: Copy.importNative.photoHint.text)
      #endif
    }
    .listRowBackground(Brand.Colors.bgSurface)
  }

  private var pageStrip: some View {
    VStack(alignment: .leading, spacing: Space.s2) {
      Text(verbatim: Copy.importNative.pageCount(model.pages.count).text)
        .bedrockType(.code)
        .foregroundStyle(Brand.Colors.textMuted)
      ScrollView(.horizontal) {
        HStack(spacing: Space.s2) {
          ForEach(model.pages.enumerated(), id: \.element.id) { index, page in
            PageThumbnail(page: page, number: index + 1) { model.removePage(page.id) }
          }
        }
        .padding(.vertical, Space.s1)
      }
      .scrollIndicators(.hidden)
    }
  }
}

/// One captured page, small, with a button to take it out.
private struct PageThumbnail: View {
  let page: ScannedPage
  let number: Int
  let remove: () -> Void

  var body: some View {
    ZStack(alignment: .topTrailing) {
      ZStack {
        Rectangle().fill(Brand.Colors.bgMuted)
        if let image = page.thumbnail {
          Image(decorative: image, scale: 1).resizable().scaledToFill()
        } else {
          Image(systemName: "doc.text")
            .foregroundStyle(Brand.Colors.textMuted)
        }
      }
      .frame(width: 64, height: 84)
      .clipShape(RoundedRectangle(cornerRadius: Radius.sm))
      .overlay(alignment: .bottomLeading) {
        Text(verbatim: Copy.display.number(number).text)
          .bedrockType(.code)
          .foregroundStyle(Brand.Colors.text)
          .padding(.horizontal, Space.s1)
          .padding(.vertical, Space.s1)
          .background(Brand.Colors.bgSurface, in: Capsule())
          .padding(Space.s1)
          .accessibilityHidden(true)
      }
      .accessibilityElement()
      .accessibilityLabel(Text(verbatim: Copy.importNative.page(number).text))

      Button(action: remove) {
        Label {
          Text(verbatim: Copy.importNative.removePage(number).text)
        } icon: {
          Image(systemName: "xmark.circle.fill")
            .symbolRenderingMode(.palette)
            .foregroundStyle(Brand.Colors.text, Brand.Colors.bgSurface)
            .bedrockType(.title3)
        }
        .labelStyle(.iconOnly)
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(.rect)
      }
      .buttonStyle(.borderless)
      .offset(x: Space.s2, y: -Space.s2)
    }
    .padding(.top, Space.s2)
    .padding(.trailing, Space.s2)
  }
}
