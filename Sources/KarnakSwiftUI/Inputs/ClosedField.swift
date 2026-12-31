import KarnakCore
import SwiftUI

/// The box of a closed field: a `select`'s or a `picker_field`'s. The text it shows, or nothing at the box's height,
/// then at the end edge the expand icon, or while `busy` the platform's small activity indicator in the icon's square.
struct ClosedFieldBox: View {
  /// The field's words: its value, or what stands in for it.
  let shown: InputText?
  let expandIcon: ResolvedIcon
  let box: PartBox
  /// The underline, if the theme gives one.
  let indicator: PartBox?
  /// Whether the box spans its input (`ChildPlacement.spans`).
  let spans: Bool
  var busy = false

  var body: some View {
    HStack(spacing: 0) {
      Group {
        if let shown {
          InputTextView(shown)
        } else {
          // An empty `Group` is no view, so the frame below would not span a `fill` box with nothing in it.
          Color.clear.frame(width: 0, height: 0)
        }
      }
      .frame(maxWidth: spans ? .infinity : nil, alignment: .leading)
      endMark
    }
    .partBox(box)
    .underline(indicator, in: box)
  }

  @ViewBuilder private var endMark: some View {
    if busy {
      let side = points(dp: expandIcon.size)
      ProgressView().controlSize(.small).frame(width: side, height: side)
    } else {
      VectorIconView(expandIcon)
    }
  }
}

extension View {
  /// What the control of a closed field does whatever it opens: it reports its press, takes keyboard focus unless the
  /// input is disabled, and is read by the input's name, then `value`, then the input's hint
  /// (``ResolvedInput/accessibleHint``). An options error that is `unseen` is read after the hint, with its retry as
  /// an action.
  func closedFieldControl(
    _ input: ResolvedInput, value: String?, unseen: OptionsError?, pressed: Binding<Bool>,
    focused: FocusState<Bool>.Binding
  ) -> some View {
    buttonStyle(PressTrackingStyle(pressed: pressed))
      .focused(focused)
      .disabled(!input.enabled)
      .accessibilityLabel(input.accessibleName)
      .accessibilityHint(
        [input.accessibleHint, unseen?.message.words ?? ""]
          .filter { !$0.isEmpty }.joined(separator: ", ")
      )
      .accessibilityValue(value ?? "")
      .modifier(RetryAction(error: unseen))
  }
}
