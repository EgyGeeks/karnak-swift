import KarnakCore
import SwiftUI

/// `picker_field` (`docs/renderer-contract.md`, Inputs, `ResolvedPickerField`): the closed box of a `select` as one
/// button, which runs the node's click to open the author's own picker and never reports a value. A tap does nothing
/// while it is disabled or read-only. A tap takes focus from a text field, so its keyboard goes away; the field itself
/// reports focus from the tap until another input takes it, so also while its picker is open, and is drawn `focused`
/// only while it has keyboard focus. While `busy` it is marked as updating, and VoiceOver reads the engine's loading
/// words after its value. When the list that checks its value failed, the options error and its retry stand under the
/// box, as a select's do. With `drawsStatus` false neither is drawn: the box keeps its icon, and VoiceOver hears both
/// from the button.
struct PickerFieldView: View {
  let field: ResolvedPickerField
  let placement: ChildPlacement
  @State private var pressed = false
  @State private var hovered = false
  /// From a tap, which gives a button no focus of the system's, until focus moves to another input.
  @State private var tapped = false
  @FocusState private var focused: Bool
  @Environment(\.karnakActions) private var actions
  @Environment(\.karnakInputs) private var inputs
  @Environment(\.karnakInputFocus) private var focus

  var body: some View {
    let drawn = restyled(
      field, for: activeInteractions(pressed: pressed, hovered: hovered, focused: focused))
    InputFrame(input: drawn, placement: placement, label: drawn.label, support: drawn.error) {
      VStack(alignment: .leading, spacing: 0) {
        Button(action: open) {
          ClosedFieldBox(
            shown: drawn.display ?? drawn.placeholder, expandIcon: drawn.expandIcon,
            box: drawn.control, indicator: drawn.indicator, spans: placement.spans(drawn),
            busy: drawn.busy && drawn.drawsStatus)
        }
        .closedFieldControl(
          drawn, value: spokenValue(of: drawn),
          unseen: drawn.drawsStatus ? nil : drawn.optionsError,
          pressed: $pressed, focused: $focused
        )
        // iOS has no busy trait, and `.updatesFrequently` gives VoiceOver no words: the value says that it loads.
        .accessibilityAddTraits(drawn.busy ? .updatesFrequently : [])
        if drawn.drawsStatus, let error = drawn.optionsError { OptionsErrorView(error: error) }
      }
    }
    .onHover { hovered = $0 }
    .onReceive(focus.moves) { if $0 != field.key.value { tapped = false } }
    .reportsFocus(field.key, focused || tapped, to: inputs)
    .takesFocusRequests(field.key.value, focus: focus, focused: $focused)
  }

  private func spokenValue(of drawn: ResolvedPickerField) -> String {
    [(drawn.display ?? drawn.placeholder)?.words, drawn.semantics.stateDescription]
      .compactMap { $0 }.joined(separator: ", ")
  }

  private func open() {
    guard field.acceptsEdits, let handle = field.onClick else { return }
    tapped = true
    focus.moved(to: field.key.value)
    actions.click(handle)
  }
}
