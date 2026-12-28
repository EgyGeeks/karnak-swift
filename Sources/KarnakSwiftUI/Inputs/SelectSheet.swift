import KarnakCore
import SwiftUI

/// A `select` with `presentation: "sheet"` (ADR 0062, D11; `docs/renderer-contract.md`, Choice status): the options in
/// a sheet titled with the select's `title`, at medium height and draggable to large, with a search field that filters
/// them by the engine's rule (`OptionSearch`), so every renderer finds the same options for the same query. The
/// empty field says the engine's `searchHint`, a row ends with its option's `trailing`, and the ``ChoiceSheetShell`` is
/// shared with a checkbox group's sheet. The
/// selected option is checked; picking an enabled one sends its value and closes the sheet, and dismissing it changes
/// nothing. While the options reload the sheet keeps them, dimmed and not pickable. When it lists nothing it says why:
/// the engine's `noMatchesText` for a query, else its `sheetNotice` ("Loading options", "Choose City first", "No
/// options"); an options error shows under the list with its retry, which works while the sheet stays open. A disabled
/// option is shown and can't be picked.
///
/// VoiceOver hears each of these once, without focus moving, and the engine's `loadedText` when options take the place
/// of the loading text. The announcement of a landing is the select's own (``ChoiceAnnouncement``), which is heard over
/// the sheet too; the engine gives no `loadedText` then, so one of the two is said.
struct SelectSheet: View {
  let select: ResolvedSelect
  /// Picks the option with this value; the select closes the sheet.
  let pick: (String) -> Void
  @State private var query = ""
  /// The sheet covers the whole phone, where it has no Done and no swipe closes it: it gets a close button.
  @Environment(\.karnakChoiceSheetCovers) private var covers
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    let matches = SelectSheet.matches(select.options, query)
    ChoiceSheetShell(
      title: select.title ?? select.accessibleName, searchHint: select.searchHint, query: $query,
      close: select.sheetBody.flatMap { body in
        covers ? (text: body.closeText, action: { dismiss() }) : nil
      },
      searchClears: select.sheetBody?.searchClears ?? 0,
      minHeight: select.menu.minHeight.map { points(dp: $0.floatValue) }
    ) {
      ChoiceSheetList(status: SheetStatus(select), matches: matches, query: query) { row($0) }
    }
    .modifier(SelectSheetVoice(select: select, missed: SelectSheet.missedText(select, matches)))
  }

  private func row(_ option: ResolvedOption) -> some View {
    Button {
      guard option.enabled, !select.busy else { return }
      pick(option.value)
    } label: {
      HStack {
        Text(verbatim: option.label.words)
        Spacer(minLength: optionTrailingGap)
        if let trailing = option.trailing { InputTextView(trailing) }
        if option.value == select.selected {
          Image(systemName: "checkmark").accessibilityHidden(true)
        }
      }
      .contentShape(Rectangle())
    }
    .foregroundStyle(option.enabled ? Color.primary : Color.secondary)
    .disabled(!option.enabled)
    .accessibilityLabel(option.spokenLabel)
    .accessibilityAddTraits(option.value == select.selected ? .isSelected : [])
  }

  /// ``SheetStatus/emptyText(query:)`` of the select.
  static func emptyText(_ select: ResolvedSelect, query: String) -> String? {
    SheetStatus(select).emptyText(query: query)
  }

  /// ``SheetStatus/statusText`` of the select.
  static func statusText(_ select: ResolvedSelect) -> String? { SheetStatus(select).statusText }

  /// ``SheetStatus/missedText(_:)`` of the select.
  static func missedText(_ select: ResolvedSelect, _ matches: [ResolvedOption]) -> String? {
    SheetStatus(select).missedText(matches)
  }

  /// The options whose label or a keyword matches `query`, in their order: the engine's matcher, shared with the other
  /// renderers.
  static func matches(_ options: [ResolvedOption], _ query: String) -> [ResolvedOption] {
    OptionSearch.shared.filter(options: options, query: query)
  }
}

/// Tells VoiceOver where the options of an open choice sheet stand, each text once and without moving focus: the
/// status it opens with and each later one, `missed` when a search starts to match nothing, and the engine's
/// `loadedText` when options take the place of the loading text.
struct SelectSheetVoice: ViewModifier {
  let status: SheetStatus
  let missed: String?
  /// The sheet showed that the options load, and none came since.
  @State private var waited = false

  init(status: SheetStatus, missed: String?) {
    self.status = status
    self.missed = missed
  }

  init(select: ResolvedSelect, missed: String?) {
    self.init(status: SheetStatus(select), missed: missed)
  }

  func body(content: Content) -> some View {
    content
      .onAppear { post(status.statusText) }
      .onChange(of: status.statusText) { _, text in post(text) }
      .onChange(of: missed) { _, text in post(text) }
      .onChange(of: status.busy && status.options.isEmpty, initial: true) { _, loading in
        if loading { waited = true }
      }
      .onChange(of: status.options.isEmpty) { _, empty in
        guard waited, !empty else { return }
        waited = false
        post(status.loadedText)
      }
  }

  private func post(_ text: String?) {
    if let text { ChoiceAnnouncer.post(text) }
  }
}
