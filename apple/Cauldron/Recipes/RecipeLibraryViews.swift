import Bedrock
import CauldronKit
import SwiftUI

/// What the library says when a search or a tag matches no recipe, with the way back.
struct NoMatchesView: View {
  /// How many recipes are still being read for search, while that is going on (the runner's
  /// `stillReading`), and what is typed: with both, the view says so, since the recipe that
  /// would match may be one of them.
  var stillReading: Int?
  var search = ""
  let onClear: () -> Void

  /// The line about recipes still being read, under a search that found nothing.
  var readingNotice: CopyString? {
    RecipeLibrary.readingNotice(stillReading: stillReading, search: search)
  }

  var body: some View {
    ContentUnavailableView {
      Label {
        Text(verbatim: Copy.library.noMatches.text)
          .bedrockType(.body)
          .foregroundStyle(Brand.Colors.textMuted)
      } icon: {
        Image(systemName: "magnifyingglass")
          .foregroundStyle(Brand.Colors.accent)
      }
    } description: {
      if let notice = readingNotice {
        Text(verbatim: notice.text)
          .bedrockType(.callout)
          .foregroundStyle(Brand.Colors.textMuted)
      }
    } actions: {
      Button(action: onClear) {
        Text(verbatim: Copy.library.clearFilters.text)
      }
      .buttonStyle(.brandProminent)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Brand.Colors.bg)
  }
}

/// The heading over the results that needed forgiving: a typo, another name or a missing word.
/// Library lists show it as a section header and ⌘K as a label.
struct CloseMatchesHeader: View {
  var body: some View {
    Text(verbatim: Copy.libraryNative.closeMatches.text)
      .bedrockType(.callout)
      .foregroundStyle(Brand.Colors.textMuted)
      .textCase(nil)
      .accessibilityAddTraits(.isHeader)
  }
}

/// The close and partial matches under their Close matches heading, or nothing when there are
/// none. Every surface that lists matches uses it after its exact rows: library lists, the Log
/// and Stir sheets lay it out as a list section, ⌘K as rows in a stack.
struct CloseMatchesSection<Row: View>: View {
  enum Layout {
    /// A `Section` with the heading as its header, for a `List`.
    case section
    /// The heading, then the rows, for a stack.
    case stack
  }

  /// The matches as found; the exact ones are left to the caller.
  let matches: [RecipeMatch]
  var layout = Layout.section
  @ViewBuilder let row: (RecipeMatch) -> Row

  var body: some View {
    let close = matches.close
    if !close.isEmpty {
      switch layout {
      case .section:
        Section {
          ForEach(close) { match in row(match) }
        } header: {
          CloseMatchesHeader()
        }
      case .stack:
        CloseMatchesHeader()
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal, Space.s2)
          .padding(.top, Space.s2)
        ForEach(close) { match in row(match) }
      }
    }
  }
}

/// The one line under a close match that says what it matched.
struct MatchReasonLine: View {
  let text: String
  var lines = 2

  var body: some View {
    Text(verbatim: text)
      .bedrockType(.callout)
      .foregroundStyle(Brand.Colors.textMuted)
      .lineLimit(lines)
      .multilineTextAlignment(.leading)
  }
}

/// The last line of a search's results while recipes are still being read for search.
struct SearchReadingFooter: View {
  let count: Int

  var body: some View {
    Text(verbatim: Copy.libraryNative.stillReading(count).text)
      .bedrockType(.callout)
      .foregroundStyle(Brand.Colors.textMuted)
      .multilineTextAlignment(.leading)
      .frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// A tag's new name. It stays open with what is wrong with the name until the name is good.
struct TagRenameSheet: View {
  /// The tag's name now.
  let name: String
  /// Renames the tag; what went wrong, or nil when it worked.
  let onRename: (String) -> RecipeTagRename.Failure?
  @State private var text = ""
  @State private var failure: RecipeTagRename.Failure?
  @FocusState private var focused: Bool
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Space.s3) {
        Text(verbatim: Copy.libraryNative.renameTagTitle(name).text)
          .bedrockType(.title2)
          .accessibilityAddTraits(.isHeader)
        TextField(Copy.libraryNative.renameTagField.text, text: $text)
          .bedrockType(.body)
          .textFieldStyle(.plain)
          .padding(Space.s3)
          .background(Brand.Colors.bgSurface, in: RoundedRectangle(cornerRadius: Radius.md))
          .overlay {
            RoundedRectangle(cornerRadius: Radius.md)
              .stroke(
                failure == nil ? Brand.Colors.borderStrong : Brand.Colors.danger, lineWidth: 1)
          }
          .focused($focused)
          .autocorrectionDisabled()
          .onSubmit(save)
          .onChange(of: text) { failure = nil }
        if let failure {
          Text(verbatim: failure.message.text)
            .bedrockType(.callout)
            .foregroundStyle(Brand.Colors.dangerText)
        }
        HStack {
          Spacer()
          Button(role: .cancel) {
            dismiss()
          } label: {
            Text(verbatim: Copy.recipeView.cancel.text)
          }
          .keyboardShortcut(.cancelAction)
          Button(action: save) {
            Text(verbatim: Copy.libraryNative.renameTagSave.text)
          }
          .buttonStyle(.brandProminent)
          .keyboardShortcut(.defaultAction)
        }
      }
      .padding(Space.s5)
    }
    .scrollBounceBehavior(.basedOnSize)
    .sheetCanvas()
    #if os(macOS)
      .frame(minWidth: 380)
    #else
      .presentationDetents([.medium, .large])
    #endif
    .onAppear {
      text = name
      focused = true
    }
  }

  private func save() {
    if let failure = onRename(text) {
      self.failure = failure
    } else {
      dismiss()
    }
  }
}

/// The tag filters above the library: All tags, then each tag, as chips that scroll sideways.
/// The chosen one is `primarySubtle` with `primaryText`; the rest are outlined in
/// `borderStrong`. A chosen tag can be renamed from its menu.
struct TagFilterBar: View {
  let options: [TagOption]
  @Binding var selection: String?
  let onRename: () -> Void

  var body: some View {
    ScrollView(.horizontal) {
      HStack(spacing: Space.s2) {
        chip(Copy.library.allTags.text, key: nil)
        ForEach(options) { option in
          chip(option.name, key: option.key)
            .accessibilityLabel(Text(verbatim: option.label))
        }
      }
      .padding(.horizontal, Space.s4)
    }
    .scrollIndicators(.hidden)
  }

  private func chip(_ title: String, key: String?) -> some View {
    let chosen = selection == key
    return Button {
      selection = key
    } label: {
      Text(verbatim: title)
        .bedrockType(.callout)
        .lineLimit(1)
        .padding(.horizontal, Space.s3)
        .frame(minHeight: 32)
        .foregroundStyle(chosen ? Brand.Colors.primaryText : Brand.Colors.text)
        .background(chosen ? Brand.Colors.primarySubtle : Color.clear, in: Capsule())
        .overlay {
          Capsule().stroke(chosen ? Color.clear : Brand.Colors.borderStrong)
        }
        // The pill is 32pt; the tap target is the full 44.
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(chosen ? .isSelected : [])
    .accessibilityActions {
      if chosen, key != nil {
        Button(action: onRename) {
          Text(verbatim: Copy.libraryNative.renameTag.text)
        }
      }
    }
    .contextMenu {
      if chosen, key != nil {
        Button(action: onRename) {
          Text(verbatim: Copy.libraryNative.renameTag.text)
        }
      }
    }
  }
}
