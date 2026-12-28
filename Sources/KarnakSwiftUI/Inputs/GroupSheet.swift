import KarnakCore
import SwiftUI

/// Where focus goes in a ``GroupSheet`` once a chip is gone.
enum PickFocus: Hashable {
  /// The chip of the option with this value.
  case chip(String)
  /// The text of the empty row of chips.
  case row

  /// Where it goes after the chip of `removed`: the next chip, else the one before, else the row's text. Never the
  /// search field, which would raise the keyboard. Asked before `picks` has dropped the chip.
  static func after(_ removed: String, in picks: SheetPicks) -> PickFocus {
    picks.focusAfter(removed: removed).map(PickFocus.chip) ?? .row
  }
}

/// A chip being taken out, and where focus goes once it is gone.
struct PickLeaving: Equatable {
  let value: String
  let next: PickFocus
  /// Whether a hardware keyboard was on the chip. Asked at the tap: once the chip is gone its focus is too.
  let keyboard: Bool

  /// `nil` for a tap that sends nothing (the group is busy, disabled or read-only): the chip stays, so no focus waits
  /// for it to go.
  init?(_ value: String, of group: ResolvedCheckboxGroup, picks: SheetPicks, keyboard: PickFocus?) {
    guard group.values(toggling: value) != nil else { return nil }
    self.value = value
    next = PickFocus.after(value, in: picks)
    self.keyboard = keyboard == .chip(value)
  }
}

/// The sheet of a `checkbox_group` with `presentation: "sheet"` (`docs/renderer-contract.md`, Choice sheet): the title
/// with Done at the end of its row, the search field, the picks as chips on one line that scrolls sideways, then the
/// options with their ticks. A tick counts at once and the sheet stays open; Done, or dismissing it, only closes it.
/// Which rows and chips show, and in which order, is ``SheetPicks``'s to say, from the opening on.
struct GroupSheet: View {
  let group: ResolvedCheckboxGroup
  let sheet: ResolvedChoiceSheet
  /// Ticks or unticks the option with this value.
  let toggle: (String) -> Void
  /// Closes the sheet.
  let done: () -> Void
  @State private var query = ""
  @State private var picks: SheetPicks
  @State private var leaving: PickLeaving?
  @AccessibilityFocusState private var spoken: PickFocus?
  @FocusState private var keyboard: PickFocus?

  init(
    group: ResolvedCheckboxGroup, sheet: ResolvedChoiceSheet, toggle: @escaping (String) -> Void,
    done: @escaping () -> Void
  ) {
    self.group = group
    self.sheet = sheet
    self.toggle = toggle
    self.done = done
    let opening = SheetPicks.companion.Opening
    _picks = State(
      initialValue: opening.next(offered: Self.offered(group), selected: group.selected))
  }

  private static func offered(_ group: ResolvedCheckboxGroup) -> [String] {
    group.options.map(\.option.value)
  }

  var body: some View {
    // The sheet's content is drawn again as the tree changes: the sheet in it is the newest.
    let drawn = group.sheet ?? sheet
    let status = SheetStatus(group, drawn)
    let matches = picks.listed(options: status.options, query: query, picks: drawn.picks)
    let chips = picks.ordered(offered: drawn.chips)
    let searching = !OptionSearch.shared.isEmpty(query: query)
    ChoiceSheetShell(
      title: drawn.title ?? group.accessibleName, searchHint: drawn.searchHint, query: $query,
      done: (drawn.doneText, done), searchClears: drawn.body.searchClears,
      minHeight: drawn.menu.minHeight.map { points(dp: $0.floatValue) }
    ) {
      VStack(spacing: 0) {
        if let nothingPicked = drawn.nothingPickedText {
          PickChips(
            row: PickChipRow(
              chips: chips, nothingPicked: nothingPicked, spoken: $spoken, keyboard: $keyboard,
              remove: remove)
          )
          .busyOptions(status.busy)
        }
        ChoiceSheetList(status: status, matches: matches, query: query) { row($0) }
      }
    }
    // Without a query, a list that leaves out every pick has missed nothing.
    .modifier(
      SelectSheetVoice(status: status, missed: searching ? status.missedText(matches) : nil)
    )
    .onChange(of: [Self.offered(group), group.selected]) { _, _ in
      picks = picks.next(offered: Self.offered(group), selected: group.selected)
    }
    .onChange(of: chips.map(\.option.value)) { _, values in
      guard let leaving, !values.contains(leaving.value) else { return }
      self.leaving = nil
      spoken = leaving.next
      // Only a keyboard that was on the chip moves: else the search field keeps its own.
      if leaving.keyboard { keyboard = leaving.next }
    }
  }

  private func remove(_ value: String) {
    leaving = PickLeaving(value, of: group, picks: picks, keyboard: keyboard)
    toggle(value)
  }

  private func row(_ option: ResolvedOption) -> some View {
    StyledOptionButton(option: option) {
      toggle(option.value)
    } label: { drawn in
      HStack(spacing: indicatorGap) {
        if let indicator = drawn.indicator {
          ZStack { OptionMark(option: drawn, indicator: indicator) }
            .partBox(indicator, alignment: .center)
        }
        optionContent(drawn)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .partBox(drawn.row)
    }
    .disabled(!option.enabled)
    .accessibilityLabel(option.spokenLabel)
    .accessibilityAddTraits(option.selected ? [.isSelected, .isToggle] : .isToggle)
    // The row's own box pads it, as the engine resolved it.
    .listRowInsets(EdgeInsets())
  }
}
