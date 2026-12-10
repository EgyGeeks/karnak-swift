import KarnakCore
import SwiftUI

/// `checkbox_group` (`docs/renderer-contract.md`, Inputs, `ResolvedCheckboxGroup`): its `children` in the options'
/// box, stacked from the top `spacing` apart (0 by default), in one accessibility container named by the input; the
/// options among them, however deep, are ``ChoiceOptionView``s in the group's ``ChoiceScope`` (ADR 0068). Toggling an
/// enabled option sends every value selected then, in the options' flat order, and takes focus from the other
/// inputs; the option keyed `focusKey` takes the instance's focus requests. Focus moving between options sends nothing: the group reports focus entering and leaving it. While its
/// options reload they are drawn dimmed and a toggle sends nothing; its notice or options error shows under them
/// (``ChoiceStatus``).
struct CheckboxGroupView: View {
  let group: ResolvedCheckboxGroup
  let placement: ChildPlacement
  @FocusState private var focusedOption: String?
  @Environment(\.karnakInputs) private var inputs
  @Environment(\.karnakInputFocus) private var focus

  var body: some View {
    let drawn = restyled(group, for: focusedOption != nil ? [.focused] : [])
    let status = ChoiceStatus(drawn)
    InputFrame(input: drawn, placement: placement, label: drawn.label, support: drawn.error) {
      VStack(alignment: .leading, spacing: 0) {
        choiceChildren(
          drawn.children, key: drawn.key.value, horizontal: false, spacing: drawn.spacing,
          scope: ChoiceScope(busy: status.busy, focused: $focusedOption, pick: toggle)
        )
        .busyOptions(status.busy)
        .partBox(drawn.control)
        ChoiceStatusView(status: status)
      }
      .accessibilityElement(children: .contain)
      .inputAccessibility(drawn)
    }
    .postsAnnouncement(status.announcement)
    .onChange(of: focusedOption != nil) { _, isFocused in
      inputs.send(.focusChange(group.key, isFocused))
      if isFocused { focus.moved(to: group.key.value) }
    }
    .onReceive(focus.moves) { if $0 != group.key.value { focusedOption = nil } }
    .onReceive(focus.requests) { key in
      if key == group.key.value, focus.take(key) { focusedOption = focusTarget }
    }
    .onAppear {
      if focus.take(group.key.value) { focusedOption = focusTarget }
    }
  }

  /// The option a `FocusRequest` focuses: the engine's `focusKey`.
  private var focusTarget: String? { group.focusKey?.value }

  private func toggle(_ option: ResolvedChoiceOption) {
    focus.moved(to: group.key.value)
    guard group.acceptsEdits, !group.busy, option.option.enabled else { return }
    let value = option.option.value
    let chosen = group.options.map(\.option).filter {
      $0.value == value ? !$0.selected : $0.selected
    }
    inputs.send(.selectionChange(group.key, chosen.map(\.value)))
  }
}
