import KarnakCore
import SwiftUI

/// The ``ReachableList`` of a ``ScrollingList``: its rows as last drawn, read only when a node is to be shown.
@MainActor
final class ListReach: ReachableList {
  /// The rows of the list, the pinned ones too.
  var entries: () -> [ListEntry] = { [] }
  /// Whether a person's scroll is under way.
  var isGestureActive: () -> Bool = { false }
  /// Where the rows report their frames, with the list's scroll view.
  weak var anchors: RowAnchors?
  fileprivate var proxy: ScrollViewProxy?

  func scroll(toRowWith key: String) -> Bool {
    guard let row = entries().first(where: { $0.holds(key) }) else { return false }
    if !isGestureActive() { proxy?.scrollTo(row.id, anchor: .center) }
    return true
  }

  func showTop(isDrawn: Bool) { anchors?.showTop(isDrawn: isDrawn) }

  func resume() { anchors?.resume() }
}

extension ListEntry {
  /// Whether the node `key` is drawn in this row.
  @MainActor
  fileprivate func holds(_ key: String) -> Bool {
    switch self {
    case .row(let node): NodeRenderers.holds(key, in: node)
    case .strip(let tabs): tabs.key.value == key
    case .panel(let tabs, _):
      tabs.panels.children.contains { NodeRenderers.holds(key, in: $0) }
    }
  }
}

/// Lets the screen's ``ScreenReach`` scroll this list while it is on screen.
struct ReachableRows: ViewModifier {
  let list: ListReach
  @Environment(\.karnakReach) private var reach

  func body(content: Content) -> some View {
    ScrollViewReader { proxy in
      content
        .onAppear {
          list.proxy = proxy
          reach?.register(list)
        }
        .onDisappear { reach?.unregister(list) }
    }
  }
}
