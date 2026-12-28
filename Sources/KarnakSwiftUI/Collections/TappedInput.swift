import SwiftUI
import UIKit

/// The text input a person's tap or a request of the engine's focused, until its keyboard came or the one that was up
/// changed. The room above the keyboard is not the final one before that: what is below the list rises after the change
/// was announced, and iOS alone keeps only the caret clear (#3939). So the input is looked at once more then, also when
/// ``ScreenReach`` brought it above a keyboard that was up at once: that one can still grow (#5156).
struct TappedInput {
  /// The input to bring into view once the keyboard came or changed.
  private(set) var waiting: String?

  /// The focus moved to the input `key`; `opensKeyboard` when the keyboard to come is one the person types with in it.
  mutating func focusMoved(to key: String, opensKeyboard: Bool) {
    waiting = opensKeyboard && !key.isEmpty ? key : nil
  }

  /// Forgets the input: a later keyboard moves nothing for it.
  mutating func drop() { waiting = nil }

  /// The input to bring into view now that the keyboard came: each focus's once.
  mutating func take() -> String? {
    defer { waiting = nil }
    return waiting
  }
}

/// Drawn behind an input that waits for its keyboard: a person who drags a scroll view around it drops the wait.
struct TapWatcher: UIViewRepresentable {
  let reach: ScreenReach

  func makeUIView(context: Context) -> TapWatcherView {
    let view = TapWatcherView(reach: reach)
    view.isUserInteractionEnabled = false
    view.isAccessibilityElement = false
    return view
  }

  func updateUIView(_ view: TapWatcherView, context: Context) {}
}

/// The view behind ``TapWatcher``. It only listens to the pans the scroll views have already.
final class TapWatcherView: UIView {
  private weak var reach: ScreenReach?
  private var pans: [UIPanGestureRecognizer] = []

  init(reach: ScreenReach) {
    self.reach = reach
    super.init(frame: .zero)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { nil }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    for pan in pans { pan.removeTarget(self, action: #selector(panned)) }
    pans = []
    guard window != nil else { return }
    var ancestor = superview
    while let view = ancestor {
      if let scroll = view as? UIScrollView { pans.append(scroll.panGestureRecognizer) }
      ancestor = view.superview
    }
    for pan in pans { pan.addTarget(self, action: #selector(panned)) }
  }

  @objc func panned() { reach?.dropTap() }
}
