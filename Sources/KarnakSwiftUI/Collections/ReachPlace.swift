import UIKit

/// Where a scroll view goes to show a node, in the content's coordinates.
struct ReachPlace {
  /// The part in sight: what the scroll view keeps free, less what a docked keyboard covers, also one it has not made
  /// room for yet.
  let visible: CGRect
  /// The furthest top the part in sight can have: with the content's end at its own.
  private let lastTop: CGFloat

  /// - Parameters:
  ///   - room: The part the scroll view keeps free of its insets now.
  ///   - content: The height of the content.
  ///   - keyboard: The keyboard's frame, the bar above its keys counted.
  ///   - keypadSpace: What ``KeypadRoom`` adds to the page now.
  init(room: CGRect, content: CGFloat, keyboard: CGRect? = nil, keypadSpace: CGFloat = 0) {
    var visible = room
    if let keyboard, Self.isDocked(keyboard, across: room) {
      visible.size.height = min(room.height, keyboard.minY - room.minY)
    }
    self.visible = visible
    // The keypad's space can be in the content already, and is then a part of what the keyboard covers.
    lastTop = max(content - room.height, content - keypadSpace - visible.height)
  }

  /// Whether `keyboard` covers `room` from side to side and down to its end, and leaves a part of it.
  private static func isDocked(_ keyboard: CGRect, across room: CGRect) -> Bool {
    keyboard.minX <= room.minX + 0.5 && keyboard.maxX >= room.maxX - 0.5
      && keyboard.maxY >= room.maxY - 0.5 && keyboard.minY > room.minY
  }

  /// The top the part in sight should have: `node` in its middle, clear of pinned rows and bars, or the node's start at
  /// its top when the node is taller. Nil when `node` is whole in sight already.
  func top(for node: CGRect) -> CGFloat? {
    let isWhole = node.minY >= visible.minY - 0.5 && node.maxY <= visible.maxY + 0.5
    guard !isWhole else { return nil }
    let wanted = node.height > visible.height ? node.minY : node.midY - visible.height / 2
    return max(0, min(wanted, lastTop))
  }
}
