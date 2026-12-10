import Bedrock
import CauldronKit
import SwiftUI

/// Settings › App icon: lets the cook pick among the four bundled app icons.
struct AppIconSection: View {
  @Environment(AppIconController.self) private var injectedController: AppIconController?
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @State private var fallback = AppIconController.preview()
  @State private var isErrorPresented = false
  @State private var selectionTask: Task<Void, Never>?

  private var controller: AppIconController {
    injectedController ?? fallback
  }

  private var prefersTwoColumnGrid: Bool {
    dynamicTypeSize.isAccessibilitySize
      || (horizontalSizeClass == .compact && dynamicTypeSize >= .xxLarge)
  }

  var body: some View {
    iconSection
      .brandFormRows()
      .onChange(of: controller.lastError) { _, newValue in
        isErrorPresented = newValue != nil
      }
      .onChange(of: isErrorPresented) { _, presented in
        if !presented {
          controller.clearError()
        }
      }
      .onDisappear {
        selectionTask?.cancel()
        selectionTask = nil
      }
      .alert(
        Copy.settings.appIcon.errorTitle.text,
        isPresented: $isErrorPresented,
        presenting: controller.lastError
      ) { _ in
        Button(Copy.settings.appIcon.dismissError.text) {
          controller.clearError()
        }
      } message: { message in
        Text(verbatim: message)
      }
  }

  @ViewBuilder
  private var iconSection: some View {
    #if os(macOS)
      Section {
        sectionContent
      } header: {
        sectionHeader
      } footer: {
        Text(verbatim: Copy.settings.appIcon.macNote.text)
          .bedrockType(.caption)
      }
    #else
      Section {
        sectionContent
      } header: {
        sectionHeader
      }
    #endif
  }

  private var sectionHeader: some View {
    Text(verbatim: Copy.settings.appIcon.title.text)
      .bedrockType(.caption)
  }

  private var sectionContent: some View {
    Group {
      if prefersTwoColumnGrid {
        grid(columns: 2)
      } else {
        ViewThatFits(in: .horizontal) {
          grid(columns: 4)
          grid(columns: 2)
        }
      }
    }
    .padding(.vertical, Space.s1)
  }

  private func grid(columns: Int) -> some View {
    AppIconGrid(
      columnCount: columns,
      selectedIcon: controller.selectedIcon,
      onSelect: select
    )
  }

  private func select(_ icon: AppIcon) {
    selectionTask?.cancel()
    selectionTask = Task {
      await controller.select(icon)
    }
  }
}

#if DEBUG
  #Preview("Light") {
    Form {
      AppIconSection()
    }
    .formStyle(.grouped)
    .brandForm()
    .tint(Brand.Colors.primary)
    .bedrockFontSet(.geist)
    .environment(AppIconController.preview())
    .environment(\.colorScheme, .light)
  }

  #Preview("Dark") {
    Form {
      AppIconSection()
    }
    .formStyle(.grouped)
    .brandForm()
    .tint(Brand.Colors.primary)
    .bedrockFontSet(.geist)
    .environment(AppIconController.preview(selectedIcon: .castIron))
    .environment(\.colorScheme, .dark)
  }
#endif
