import SwiftUI

/// The part of the screen in sight, where the floating layer draws (#4172, `docs/renderer-contract.md`, "The part of the
/// screen in sight"). A screen in the app's own `ScrollView` is as tall as its content, so the layer, an overlay of the
/// screen, is too: its views would sit at the content's bottom or middle, and an anchor scrolled away would still be
/// inside it. The layer keeps to its own rectangle clipped by the innermost scroll view around it instead.
enum FloatingVisibleArea {
  /// The part of the rectangle of `proxy` in sight, in its own coordinates: all of it outside a scroll view, empty
  /// when the scroll view shows none of it.
  @MainActor
  static func of(_ proxy: GeometryProxy) -> CGRect {
    clipped(CGRect(origin: .zero, size: proxy.size), by: proxy.bounds(of: .scrollView))
  }

  /// `own` clipped by a scroll view's `scroll` bounds, both in the layer's coordinates; `.zero` when they don't meet.
  static func clipped(_ own: CGRect, by scroll: CGRect?) -> CGRect {
    guard let scroll else { return own }
    let visible = own.intersection(scroll)
    return visible.isNull || visible.isEmpty ? .zero : visible
  }
}
