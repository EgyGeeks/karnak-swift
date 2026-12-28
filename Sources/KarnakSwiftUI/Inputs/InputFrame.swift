import KarnakCore
import SwiftUI

/// The node's box around an input's parts: `label` above the control (nil for a checkbox and a switch, whose label
/// sits in the control row), then the control, then `support`, the error or else the helper. The texts are hidden
/// from VoiceOver, since the control reads them.
struct InputFrame<Control: View>: View {
  /// The input to draw, already styled for its active interactions.
  let input: ResolvedInput
  let placement: ChildPlacement
  let label: InputText?
  let support: InputText?
  @ViewBuilder let control: () -> Control

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      if let label { InputTextView(label) }
      control()
      if let support { InputTextView(support) }
    }
    .nodeBox(input, placement: placement)
    .modifier(HiddenInput(hidden: input.semantics.hidden))
    .modifier(
      ReservedTouchTarget(minimum: placement.reservesTouchTarget ? touchTarget(of: input) : 0)
    )
    .modifier(NodeAppear(handle: input.onAppear))
    .modifier(NodeNear(handle: input.layout.onNear))
    .modifier(ReachTarget(key: input.key.value))
  }
}

extension ChildPlacement {
  /// Whether the controls of `input` span its box: they do unless the input wraps its content on the horizontal axis.
  /// The engine resolves a width that is a number or `fill` for an input that should span, and leaves `wrap` for a
  /// child of a row or of a scrolling carousel (`docs/renderer-contract.md`, Inputs).
  func spans(_ input: ResolvedInput) -> Bool { !wraps(.horizontal, of: input.layout) }
}

/// Hides a hidden input from VoiceOver. Applied only when hidden: `accessibilityHidden(false)` would expose the texts
/// the control reads.
struct HiddenInput: ViewModifier {
  let hidden: Bool

  func body(content: Content) -> some View {
    if hidden { content.accessibilityHidden(true) } else { content }
  }
}

extension ResolvedInput {
  /// The accessible name: `semantics.label`, which the engine sets from the label when the node has none of its own.
  var accessibleName: String { semantics.label ?? label?.words ?? "" }

  /// What VoiceOver reads after the name and value: the error while there is one, else a text field's helper, else
  /// the notice a select shows in its box ("Choose City first"; a group's notice is its own element).
  var accessibleHint: String {
    (error ?? (self as? ResolvedTextField)?.helper ?? (self as? ResolvedSelect)?.notice)?.words
      ?? ""
  }

  /// Whether the person can change the value now: enabled and not read-only (`readOnly` also covers a submission in
  /// flight).
  var acceptsEdits: Bool { enabled && !readOnly }
}

extension ResolvedTextField {
  /// What the field says under its box, which is also its VoiceOver hint: why it did not take an edit (`refusal`), else
  /// the error, else the helper.
  func support(refusal: NumberRefusal?) -> InputText? {
    number?.hint(reason: refusal) ?? error ?? helper
  }
}

/// `input` with `active` interactions also on its parts (`styleFor`) while it is interactive, else `input` itself.
func restyled<Input: ResolvedInput>(_ input: Input, for active: Set<Interaction>) -> Input {
  guard input.interactive, !active.isEmpty else { return input }
  return input.styleFor(interaction: active) as? Input ?? input
}

extension ResolvedOption {
  /// The option with `active` interactions also on its own parts while it is interactive.
  func styled(for active: Set<Interaction>) -> ResolvedOption {
    guard interactive, !active.isEmpty else { return self }
    return styleFor(interaction: active)
  }
}

/// A button style that draws its label as it is and reports whether it is pressed, for the inputs that restyle on
/// `pressed`.
struct PressTrackingStyle: ButtonStyle {
  @Binding var pressed: Bool

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .contentShape(Rectangle())
      .onChange(of: configuration.isPressed) { _, isPressed in pressed = isPressed }
  }
}

/// An option as one button, drawn in its own style for its pressed, hovered and focused states.
struct StyledOptionButton<Label: View>: View {
  let option: ResolvedOption
  let action: () -> Void
  @ViewBuilder let label: (ResolvedOption) -> Label
  @State private var pressed = false
  @State private var hovered = false
  @FocusState private var focused: Bool

  var body: some View {
    Button(action: action) {
      label(
        option.styled(
          for: activeInteractions(pressed: pressed, hovered: hovered, focused: focused)))
    }
    .buttonStyle(PressTrackingStyle(pressed: $pressed))
    .focused($focused)
    .onHover { hovered = $0 }
  }
}

extension View {
  /// The VoiceOver name and hint of an input's control.
  func inputAccessibility(_ input: ResolvedInput) -> some View {
    accessibilityLabel(input.accessibleName).accessibilityHint(input.accessibleHint)
  }
}
