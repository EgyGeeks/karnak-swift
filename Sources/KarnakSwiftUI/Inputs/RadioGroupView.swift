import KarnakCore
import SwiftUI

/// `radio_group` (`docs/renderer-contract.md`, Inputs, `ResolvedRadioGroup`): its `children` in the options' box,
/// stacked by `orientation` `spacing` apart (0 by default), in one accessibility container named by the input; the
/// options among them, however deep, are ``ChoiceOptionView``s in the group's ``ChoiceScope`` (ADR 0068). Picking an
/// enabled option sends its value, and takes focus from the other inputs; the option keyed `focusKey` takes the
/// instance's focus requests. Focus moving between options sends nothing: the group reports focus entering and
/// leaving it. While its options reload they are drawn dimmed and a pick sends nothing; its notice or options error
/// shows under them, in the same container (``ChoiceStatus``).
struct RadioGroupView: View {
  let group: ResolvedRadioGroup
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
          drawn.children, key: drawn.key.value, horizontal: drawn.orientation == .horizontal,
          spacing: drawn.spacing,
          scope: ChoiceScope(busy: status.busy, focused: $focusedOption, pick: pick)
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

  private func pick(_ option: ResolvedChoiceOption) {
    focus.moved(to: group.key.value)
    let picked = option.option
    guard group.acceptsEdits, !group.busy, picked.enabled, !picked.selected else { return }
    inputs.send(.valueChange(group.key, picked.value))
  }
}
