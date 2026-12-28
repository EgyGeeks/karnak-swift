import KarnakCore
import SwiftUI

/// The picks of a ``GroupSheet`` as chips on one line that scrolls sideways, each one button that takes its pick out,
/// named by its `removeLabel`; while there is none, the row says so and keeps its height. A chip of a disabled option
/// stays and can't be taken out.
struct PickChips: View {
  let row: PickChipRow

  var body: some View {
    ScrollView(.horizontal, showsIndicators: false) { row }
  }
}

/// The line of ``PickChips``, apart from its scroll view: tests reach no element inside a hosted `ScrollView`.
struct PickChipRow: View {
  let chips: [ResolvedPickChip]
  let nothingPicked: InputText
  var spoken: AccessibilityFocusState<PickFocus?>.Binding
  var keyboard: FocusState<PickFocus?>.Binding
  let remove: (String) -> Void

  var body: some View {
    HStack(spacing: chipGap) {
      if chips.isEmpty {
        InputTextView(nothingPicked)
          .lineLimit(1)
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(nothingPicked.words)
          .accessibilityAddTraits(.isStaticText)
          .accessibilityFocused(spoken, equals: .row)
      }
      ForEach(chips, id: \.option.value) { chip($0) }
    }
    .padding(.horizontal, chipRowInset)
    .frame(minHeight: chipRowHeight)
  }

  private func chip(_ chip: ResolvedPickChip) -> some View {
    StyledOptionButton(option: chip.option) {
      remove(chip.option.value)
    } label: { drawn in
      HStack(spacing: optionTrailingGap) {
        InputTextView(drawn.label)
        if let trailing = drawn.trailing { InputTextView(trailing) }
        VectorIconView(chip.removeIcon)
      }
      .partBox(drawn.row, alignment: .center)
      .frame(minHeight: touchHeight)
    }
    .disabled(!chip.option.enabled)
    .focused(keyboard, equals: .chip(chip.option.value))
    .accessibilityFocused(spoken, equals: .chip(chip.option.value))
    .accessibilityLabel(chip.removeLabel)
  }
}

/// Apple's minimum touch target, in points.
private let touchHeight: CGFloat = 44
/// The least height of the row, with or without chips, so the first tick moves no option: the built-in `chip` box's,
/// as on Android and the web.
private let chipRowHeight: CGFloat = 48
/// Between two chips, in points.
private let chipGap: CGFloat = 8
/// Before the first chip and after the last, in points.
private let chipRowInset: CGFloat = 16
