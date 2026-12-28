import KarnakCore
import SwiftUI

/// A `checkbox_group` with `presentation: "sheet"` (`docs/renderer-contract.md`, Choice sheet): a closed field with the
/// names of the picks, which a screen reader hears all of, or the placeholder, or the notice when the options have
/// nothing to offer. It opens ``GroupSheet`` and tells the engine each time, which may ask for the options only then.
/// The group is focused from the tap until the sheet has closed, so the message of a rule comes then and not between two
/// ticks, and focus returns to the field. An options error shows under the field with its retry.
struct CheckboxSheetField: View {
  let group: ResolvedCheckboxGroup
  let sheet: ResolvedChoiceSheet
  let placement: ChildPlacement
  @State private var sheetOpen = false
  /// From the tap until the sheet has closed.
  @State private var sheetUp = false
  @State private var pressed = false
  @State private var hovered = false
  @FocusState private var focused: Bool
  @Environment(\.karnakInputs) private var inputs
  @Environment(\.karnakInputFocus) private var focus

  var body: some View {
    let drawn = restyled(
      group,
      for: activeInteractions(pressed: pressed, hovered: hovered, focused: focused || sheetUp))
    let field = drawn.sheet ?? sheet
    let status = ChoiceStatus(drawn)
    InputFrame(input: drawn, placement: placement, label: drawn.label, support: drawn.error) {
      VStack(alignment: .leading, spacing: 0) {
        Button {
          focus.moved(to: group.key.value)
          sheetUp = true
          sheetOpen = true
          inputs.send(.pickerOpen(group.key))
        } label: {
          ChoiceFieldBox(
            shown: field.display ?? status.notice ?? field.placeholder,
            expandIcon: field.expandIcon, box: field.field, indicator: nil,
            spans: placement.spans(drawn))
        }
        .buttonStyle(PressTrackingStyle(pressed: $pressed))
        .focused($focused)
        .disabled(!drawn.enabled)
        .accessibilityLabel(drawn.accessibleName)
        .accessibilityHint((drawn.error ?? status.notice)?.words ?? "")
        .accessibilityValue(field.spokenText ?? "")
        .opacity(drawn.busy ? busyOptionsOpacity : 1)
        if let error = status.optionsError { OptionsErrorView(error: error) }
      }
    }
    // Outside the field, so the sheet's rows take neither its press tracking nor its disabled state.
    .choiceSheet(
      isPresented: $sheetOpen,
      full: field.body.size == .full,
      onDismiss: {
        sheetUp = false
        focused = true
      },
      content: {
        GroupSheet(group: group, sheet: sheet, toggle: toggle) { sheetOpen = false }
      }
    )
    .postsAnnouncement(status.announcement)
    .onHover { hovered = $0 }
    .reportsFocus(group.key, sheetUp, to: inputs)
    .takesFocusRequests(group.key.value, focus: focus, focused: $focused)
  }

  private func toggle(_ value: String) {
    if let values = group.values(toggling: value) {
      inputs.send(.selectionChange(group.key, values))
    }
  }
}
