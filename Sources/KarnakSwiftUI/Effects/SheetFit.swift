import SwiftUI

extension View {
  /// Lays this view out inside the sheet's bound, whatever its ideal height is, and reports that
  /// ideal height: the view, plus a navigation bar above it.
  ///
  /// The inset under the view is never part of it. A detent's height lies within the sheet's safe
  /// area and UIKit adds the bottom inset itself (`UISheetPresentationController.Detent.custom`), and
  /// that inset follows the keyboard and where the sheet stands: a height that counted it moved the
  /// sheet, which moved the inset, without end (#4246). The content itself still avoids the keyboard.
  /// `keypadRoom`, the space the view adds at its end for a number pad's bar (``KeypadRoom``), is left
  /// out too: it is not the content's own.
  func measuredForSheet(
    leavingOut keypadRoom: CGFloat = 0, _ report: @escaping (CGFloat) -> Void
  ) -> some View {
    SheetFitLayout(keypadRoom: keypadRoom) {
      self
      // Takes the ideal height, whatever the sheet offers, so it is measured from there.
      Color.clear
        .onGeometryChange(for: CGFloat.self) {
          $0.size.height + $0.safeAreaInsets.top
        } action: {
          report($0)
        }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
  }
}

/// A content view and a probe: the content is as tall as it needs, up to the height offered, and
/// the probe is as tall as the content needs, offered or not.
private struct SheetFitLayout: Layout {
  /// The part of the content's ideal height that is not the content's own.
  let keypadRoom: CGFloat

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let ideal = idealSize(of: subviews[0], width: proposal.width)
    return CGSize(
      width: proposal.width ?? ideal.width, height: min(ideal.height, proposal.height ?? .infinity))
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    subviews[0].place(
      at: bounds.origin, anchor: .topLeading,
      proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    let ideal = idealSize(of: subviews[0], width: bounds.width)
    subviews[1].place(
      at: bounds.origin, anchor: .topLeading,
      proposal: ProposedViewSize(width: bounds.width, height: ideal.height))
  }

  private func idealSize(of content: LayoutSubview, width: CGFloat?) -> CGSize {
    let size = content.sizeThatFits(ProposedViewSize(width: width, height: nil))
    return CGSize(width: size.width, height: max(0, size.height - keypadRoom))
  }
}
