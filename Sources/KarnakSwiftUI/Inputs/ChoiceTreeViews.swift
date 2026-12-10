import KarnakCore
import SwiftUI

/// What a radio or checkbox group gives the `choice_option` nodes below it, however deep they stand (ADR 0068, D4b):
/// whether its options reload, the focus of its options, which each option binds by its node's key, and what a tap
/// does, read from the input as drawn then.
struct ChoiceScope {
  /// The options reload: they are drawn dimmed and a pick sends nothing.
  let busy: Bool
  /// The key of the option that has focus, if one has.
  let focused: FocusState<String?>.Binding
  /// Picks or toggles the option, as the input stands now.
  let pick: @MainActor (ResolvedChoiceOption) -> Void
}

extension EnvironmentValues {
  /// The scope of the radio or checkbox group drawing the views below; nil outside one.
  @Entry var karnakChoiceScope: ChoiceScope?
}

/// A radio or checkbox group's `children`, stacked along its axis `spacing` apart, in the group's ``ChoiceScope``.
@MainActor
func choiceChildren(
  _ children: [ResolvedNode], key: String, horizontal: Bool, spacing: Float, scope: ChoiceScope
) -> some View {
  let gap = points(dp: spacing)
  let stack =
    horizontal
    ? AnyLayout(HStackLayout(alignment: .center, spacing: gap))
    : AnyLayout(VStackLayout(alignment: .leading, spacing: gap))
  return stack {
    NodeChildren(nodes: children, parent: key) {
      ChildPlacement.linear($0, axis: horizontal ? .horizontal : .vertical, stretches: false)
    }
  }
  .fixedSize(horizontal: horizontal, vertical: false)
  .environment(\.karnakChoiceScope, scope)
}

/// `choice_option` (`docs/renderer-contract.md`; ADR 0068): one option of the radio or checkbox group whose
/// ``ChoiceScope`` it stands in, wherever it stands. Its row is a button, the indicator (a circle with its dot, or a
/// box with its check mark, while selected) then the label, 12 dp apart, styled for its own pressed, hovered and
/// focused states, and full width when it `spans`, inside the node's own box. VoiceOver reads it by its label and
/// trailing text, as selected while picked and a checkbox's as a toggle; while the options reload it stays focusable but takes no
/// VoiceOver activation (`accessibilityRespondsToUserInteraction(false)`) and a pick does nothing. Outside a group's
/// scope it draws nothing.
struct ChoiceOptionView: View {
  let node: ResolvedChoiceOption
  let placement: ChildPlacement
  @Environment(\.karnakChoiceScope) private var scope
  @State private var pressed = false
  @State private var hovered = false

  var body: some View {
    if let scope {
      row(scope)
        .modifier(HiddenInput(hidden: node.semantics.hidden))
        .modifier(
          ReservedTouchTarget(minimum: placement.reservesTouchTarget ? touchTarget(of: node) : 0)
        )
        .modifier(NodeAppear(handle: node.onAppear))
        .modifier(NodeNear(handle: node.layout.onNear))
    }
  }

  private func row(_ scope: ChoiceScope) -> some View {
    let key = node.key.value
    let drawn = node.option.styled(
      for: activeInteractions(
        pressed: pressed, hovered: hovered, focused: scope.focused.wrappedValue == key))
    return Button {
      // Busy options stay enabled, so the focus a person had stays through the reload (ADR 0062, D6); a pick then
      // sends nothing.
      if !scope.busy { scope.pick(node) }
    } label: {
      HStack(spacing: indicatorGap) {
        if let indicator = drawn.indicator {
          ZStack { OptionMark(option: drawn, indicator: indicator) }
            .partBox(indicator, alignment: .center)
        }
        optionContent(drawn)
      }
      .frame(maxWidth: node.spans ? .infinity : nil, alignment: .leading)
      .partBox(drawn.row)
      // The node's box is the button's, as a `button` node's is: its explicit size is the control's, the one
      // element VoiceOver reads and a tap reaches.
      .nodeBox(node, placement: placement)
    }
    .buttonStyle(PressTrackingStyle(pressed: $pressed))
    .focused(scope.focused, equals: key)
    .disabled(!drawn.enabled)
    .onHover { hovered = $0 }
    .accessibilityLabel(node.option.spokenLabel)
    .accessibilityAddTraits(traits(selected: drawn.selected))
  }

  private func traits(selected: Bool) -> AccessibilityTraits {
    let picked: AccessibilityTraits = selected ? .isSelected : []
    return node.multiple ? picked.union(.isToggle) : picked
  }
}

/// What a selected option shows in its indicator: a checkbox's check mark, else a radio's dot.
private struct OptionMark: View {
  let option: ResolvedOption
  let indicator: PartBox

  var body: some View {
    if option.selected {
      if let mark = option.mark {
        VectorIconView(mark)
      } else if let dot = option.dot {
        InputDot(
          diameter: points(dp: dot.floatValue),
          color: indicator.content.map(resolvedColor) ?? .clear)
      }
    }
  }
}

/// `choice_section` (`docs/renderer-contract.md`; ADR 0068, D9): its header above its children, `spacing` apart, in
/// one accessibility container. The header is a heading named by its label, which VoiceOver reads before the options;
/// it is not focusable.
struct ChoiceSectionView: View {
  let section: ResolvedChoiceSection

  var body: some View {
    VStack(alignment: .leading, spacing: points(dp: section.spacing)) {
      InputTextView(section.label)
        .partBox(section.header)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(section.label.words)
        .accessibilityAddTraits(.isHeader)
      NodeChildren(nodes: section.children, parent: section.key.value) {
        ChildPlacement.linear($0, axis: .vertical, stretches: false)
      }
    }
    .accessibilityElement(children: .contain)
  }
}
