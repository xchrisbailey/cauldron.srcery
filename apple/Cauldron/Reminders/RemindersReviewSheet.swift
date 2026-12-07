import Bedrock
import CauldronKit
import SwiftUI

/// Variant A review sheet for sending scaled, unit-converted recipe ingredients to Apple Reminders.
struct RemindersReviewSheet: View {
  @Environment(\.dismiss) private var dismiss
  @Environment(RemindersService.self) private var reminders: RemindersService?
  @State private var fallbackReminders = RemindersService.inMemory()
  @State private var model: RemindersReviewModel
  @State private var submitTask: Task<Void, Never>?
  private let onSent: (_ count: Int, _ listTitle: String) -> Void

  init(
    recipe: RecipeRecord,
    scale: Scale,
    initialUnits: UnitSystemChoice,
    onSent: @escaping (_ count: Int, _ listTitle: String) -> Void = { _, _ in }
  ) {
    _model = State(
      initialValue: RemindersReviewModel(
        recipe: recipe,
        scale: scale,
        unitChoice: initialUnits
      )
    )
    self.onSent = onSent
  }

  init(
    model: RemindersReviewModel,
    onSent: @escaping (_ count: Int, _ listTitle: String) -> Void = { _, _ in }
  ) {
    _model = State(initialValue: model)
    self.onSent = onSent
  }

  private var service: RemindersService {
    reminders ?? fallbackReminders
  }

  private var activeList: RemindersListSummary? {
    model.activeList(in: service)
  }

  private var nonReadyNotice: RemindersSheetNoticeBanner.Kind? {
    switch service.authorization {
    case .notDetermined:
      return .notDetermined
    case .denied:
      return .denied
    case .restricted:
      return .restricted
    case .authorized:
      if service.writableLists.isEmpty {
        return .noLists
      }
      if activeList == nil {
        if let oneOffID = model.oneOffListID, !oneOffID.isEmpty {
          if let title = model.lastOneOffListTitle {
            return .missingList(title)
          }
          return .noListSelected
        }
        if case .missing(let fallbackTitle) = service.resolution {
          return .missingList(fallbackTitle)
        }
        return .noListSelected
      }
      return nil
    }
  }

  private var isSubmitLocked: Bool {
    model.isSubmitting || submitTask != nil
  }

  private var ctaDisabled: Bool {
    model.selection.selectedCount == 0 || isSubmitLocked || activeList == nil
  }

  private var ctaTitle: String {
    let count = model.selection.selectedCount
    guard count > 0 else {
      return Copy.reminders.sheet.selectItemsPrompt.text
    }
    guard let activeList else {
      return Copy.reminders.sheet.title.text
    }
    return Copy.reminders.sheet.addItems(count, to: activeList.title).text
  }

  var body: some View {
    NavigationStack {
      VStack(spacing: 0) {
        topControls
        checklistForm
      }
      .background(Brand.Colors.bg)
      .navigationTitle(Copy.reminders.sheet.title.text)
      #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
      #endif
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(action: cancel) {
            Label {
              Text(verbatim: Copy.reminders.sheet.cancel.text)
            } icon: {
              Image(systemName: "xmark")
            }
          }
          .disabled(isSubmitLocked)
        }
      }
    }
    .safeAreaInset(edge: .bottom, spacing: 0) {
      bottomBar
    }
    .interactiveDismissDisabled(isSubmitLocked)
    #if os(macOS)
      .frame(minWidth: 460, idealWidth: 520, minHeight: 540, idealHeight: 680)
    #endif
  }

  private var topControls: some View {
    VStack(alignment: .leading, spacing: Space.s3) {
      if !model.selection.canRewriteIngredients {
        RemindersSheetNoticeBanner(kind: .partialRead)
          .brandCard(padding: Space.s3)
      }
      metadataBar
      Picker(selection: $model.unitChoice) {
        Text(verbatim: Copy.recipeView.asWritten.text).tag(UnitSystemChoice.asWritten)
        Text(verbatim: Copy.recipeView.metric.text).tag(UnitSystemChoice.metric)
        Text(verbatim: Copy.recipeView.us.text).tag(UnitSystemChoice.us)
      } label: {
        Text(verbatim: Copy.recipeView.units.text)
      }
      .pickerStyle(.segmented)
      .labelsHidden()
      .disabled(isSubmitLocked)
      selectionBar
    }
    .padding(.horizontal, Space.s4)
    .padding(.top, Space.s3)
    .padding(.bottom, Space.s1)
    .background(Brand.Colors.bg)
  }

  private var metadataBar: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: Space.s2) {
        targetListPill(singleLine: true)
          .fixedSize(horizontal: true, vertical: false)
        Spacer(minLength: Space.s2)
        scaleBadge
          .fixedSize(horizontal: true, vertical: false)
      }
      VStack(alignment: .leading, spacing: Space.s2) {
        targetListPill(singleLine: false)
        scaleBadge
      }
    }
  }

  private func targetListPill(singleLine: Bool) -> some View {
    RemindersTargetListMenu(
      service: service,
      activeList: activeList,
      isDisabled: isSubmitLocked,
      singleLine: singleLine
    ) { listID, title in
      model.selectOneOffList(listID, title: title)
    }
  }

  private var scaleBadge: some View {
    Text(verbatim: RecipeScale.label(model.scale))
      .bedrockType(.code)
      .foregroundStyle(Brand.Colors.textMuted)
      .padding(.horizontal, Space.s2)
      .padding(.vertical, Space.s1)
      .background(Brand.Colors.bgSubtle, in: Capsule())
  }

  private var selectionBar: some View {
    HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
      Text(
        verbatim: Copy.reminders.sheet.selectedCount(
          model.selection.selectedCount,
          total: model.selection.totalCount
        ).text
      )
      .bedrockType(.callout)
      .foregroundStyle(Brand.Colors.textMuted)
      .monospacedDigit()
      Spacer(minLength: Space.s2)
      Button(action: model.toggleAll) {
        Text(
          verbatim: model.selection.allSelected
            ? Copy.reminders.sheet.deselectAll.text
            : Copy.reminders.sheet.selectAll.text
        )
        .bedrockType(.callout)
        .foregroundStyle(Brand.Colors.primaryText)
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .disabled(model.selection.totalCount == 0 || isSubmitLocked)
    }
  }

  private var checklistForm: some View {
    Form {
      if let nonReadyNotice {
        Section {
          RemindersSheetNoticeBanner(kind: nonReadyNotice)
        }
        .brandFormRows()
      }
      ForEach(model.selection.sections) { section in
        Section {
          ForEach(section.rows) { row in
            let preview = model.selection.preview(for: row, system: model.unitChoice)
            Toggle(isOn: $model[selected: row.id]) {
              RemindersIngredientRowLabel(preview: preview)
            }
            .tint(Brand.Colors.primary)
            .disabled(isSubmitLocked)
          }
        } header: {
          if let heading = section.heading {
            Text(verbatim: heading)
              .bedrockType(.caption)
          }
        }
        .brandFormRows()
      }
    }
    .formStyle(.grouped)
    .brandSectionSpacing()
    .brandForm()
  }

  private var bottomBar: some View {
    VStack(spacing: 0) {
      Rectangle()
        .fill(Brand.Colors.border)
        .frame(height: 1)
      VStack(alignment: .leading, spacing: Space.s2) {
        if let failedList = model.saveErrorListTitle {
          Label {
            Text(verbatim: Copy.reminders.sheet.saveFailed(failedList).text)
              .bedrockType(.callout)
          } icon: {
            Image(systemName: "exclamationmark.triangle")
          }
          .foregroundStyle(Brand.Colors.dangerText)
          .frame(maxWidth: .infinity, alignment: .leading)
          .accessibilityElement(children: .combine)
        }
        Button(action: submit) {
          HStack(spacing: Space.s2) {
            if isSubmitLocked {
              ProgressView()
                .controlSize(.small)
                .tint(Brand.Colors.onPrimary)
            }
            Text(verbatim: ctaTitle)
          }
          .frame(maxWidth: .infinity)
        }
        .buttonStyle(.brandProminent)
        .disabled(ctaDisabled)
      }
      .padding(.horizontal, Space.s4)
      .padding(.vertical, Space.s3)
      .background(Brand.Colors.bg)
    }
  }

  private func cancel() {
    guard !isSubmitLocked else { return }
    dismiss()
  }

  private func submit() {
    guard !isSubmitLocked else { return }
    submitTask = Task {
      defer { submitTask = nil }
      if let sent = await model.submit(using: service) {
        dismiss()
        onSent(sent.count, sent.listTitle)
      }
    }
  }
}

#if DEBUG
  #Preview("Light") {
    let model = RemindersReviewModel(
      ingredients: [
        Ingredient(
          section: "Dough",
          quantity: Quantity(min: 250, max: nil),
          unit: .ml,
          item: "warm milk",
          note: nil,
          optional: false,
          alt: nil,
          original: "250 ml warm milk",
          itemKey: "warm milk"
        ),
        Ingredient(
          section: "Dough",
          quantity: nil,
          unit: nil,
          item: "cardamom",
          note: "freshly ground",
          optional: true,
          alt: nil,
          original: "cardamom, freshly ground (optional)",
          itemKey: "cardamom"
        ),
      ],
      recipeTitle: "Buns",
      servings: 12,
      scale: .servings(12),
      unitChoice: .asWritten,
      canRewriteIngredients: true
    )
    RemindersReviewSheet(model: model)
      .bedrockFontSet(.geist)
      .environment(\.colorScheme, .light)
  }

  #Preview("Dark") {
    let model = RemindersReviewModel(
      ingredients: [
        Ingredient(
          section: nil,
          quantity: Quantity(min: 1.5, max: nil),
          unit: .cup,
          item: "flour",
          note: "sifted",
          optional: false,
          alt: AltMeasure(quantity: Quantity(min: 190, max: nil), unit: .g),
          original: "1 1/2 cups (190g) flour, sifted",
          itemKey: "flour"
        )
      ],
      recipeTitle: "Cake",
      servings: 8,
      scale: .servings(8),
      unitChoice: .asWritten,
      canRewriteIngredients: false
    )
    RemindersReviewSheet(model: model)
      .bedrockFontSet(.geist)
      .environment(\.colorScheme, .dark)
  }
#endif
