import KarnakCore
import SwiftUI

/// The closed field of a choice: a `select`'s box, and that of a `checkbox_group` in a sheet. The text it shows, or
/// nothing at the box's height, then the expand icon at the end edge.
struct ChoiceFieldBox: View {
  /// The choice, else the notice or the placeholder.
  let shown: InputText?
  let expandIcon: ResolvedIcon
  let box: PartBox
  /// The underline; a group's field has none.
  let indicator: PartBox?
  /// Whether the box spans its input (`ChildPlacement.spans`).
  let spans: Bool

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
      VectorIconView(expandIcon)
    }
    .partBox(box)
    .underline(indicator, in: box)
  }
}
