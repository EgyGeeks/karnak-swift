import UIKit

/// A keyboard as the system announced it.
struct AnnouncedKeyboard {
  /// Where it ends up, in the coordinates of ``screen``; the bar above its keys counts.
  let frame: CGRect
  /// The screen it is on; nil when the system named none.
  weak var screen: UIScreen?

  init?(_ notification: Notification) {
    let end = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect
    guard let end else { return nil }
    frame = end
    screen = notification.object as? UIScreen
  }

  /// Its frame in the coordinates of `view`; nil when `view` is in no window, or on another screen.
  @MainActor
  func frame(in view: UIView) -> CGRect? {
    guard let window = view.window, screen == nil || screen === window.screen else { return nil }
    // The frame is the screen's: in Split View and Stage Manager the window starts elsewhere.
    return view.convert(window.screen.coordinateSpace.convert(frame, to: window), from: window)
  }
}

/// The input a move brought into view for the focus, whose keyboard is still to come (#5077): the room the page had then
/// is not the room it has above the keyboard. It is over once the keyboard has come.
@MainActor
struct KeyboardFollow {
  /// A scroll view around the input, and where the move left it.
  private struct Place {
    weak var scroll: UIScrollView?
    let offset: CGFloat
  }

  /// The key of the input.
  let key: String
  private var places: [Place] = []

  init(key: String) { self.key = key }

  /// The move left `scrolls`, the ones around the input, where they are now.
  mutating func moved(_ scrolls: [UIScrollView]) {
    places = scrolls.map { Place(scroll: $0, offset: $0.contentOffset.y) }
  }

  /// Whether the input is still where the move left it: nothing scrolled since, a person least of all.
  var isInPlace: Bool {
    !places.isEmpty
      && places.allSatisfy { place in
        guard let scroll = place.scroll else { return false }
        return !scroll.isTracking && abs(scroll.contentOffset.y - place.offset) <= 1
      }
  }

  /// Whether `keyboard` comes over what scrolls around the input. One that leaves, as the last field's does, doesn't.
  func isCovered(by keyboard: AnnouncedKeyboard) -> Bool {
    places.contains { place in
      guard let scroll = place.scroll else { return false }
      return keyboard.frame(in: scroll).map(scroll.bounds.intersects) ?? false
    }
  }
}
