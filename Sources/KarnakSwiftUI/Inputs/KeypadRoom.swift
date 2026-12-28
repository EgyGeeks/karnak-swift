import Observation
import SwiftUI
import UIKit

/// The space a screen adds at its end while the bar of ``KeypadActionKey`` is up, so what ends the page can stand clear
/// of the bar (`docs/renderer-contract.md`, IME actions, #5077): only what iOS leaves out of the room it makes for the
/// keyboard. `@Observable`, so only the end of the page redraws when it changes.
@Observable
@MainActor
final class KeypadRoom {
  /// The points to add; 0 without a bar, and where iOS makes all the room itself.
  private(set) var height: CGFloat = 0

  /// What the page is short of now, whether a bar shows or not; nil until the page is in a window.
  @ObservationIgnored var shortage: (() -> CGFloat)?
  /// The keys of the fields that show the bar: one, or two for a moment while focus moves between them.
  @ObservationIgnored private var bars: Set<String> = []
  @ObservationIgnored private var isReading = false

  /// The field `key` shows the bar, or no longer does.
  func bar(of key: String, isShown: Bool) {
    let changed = isShown ? bars.insert(key).inserted : bars.remove(key) != nil
    if changed { readSoon() }
  }

  /// Reads the shortage once the changes under way are through: focus that moves from one number field to the next takes
  /// the bar from one and gives it to the other, and a change during a view update is not allowed.
  func readSoon() {
    guard !isReading else { return }
    isReading = true
    DispatchQueue.main.async { [weak self] in
      self?.isReading = false
      self?.read()
    }
  }

  /// Reads the shortage now.
  func read() {
    // Read without a bar too: the page learns there what it keeps at its end without a keyboard.
    let missing = shortage?() ?? 0
    let needed = bars.isEmpty ? 0 : missing
    if abs(needed - height) > 0.5 { height = needed }
  }
}

/// Where a page is, in its window's coordinates.
struct KeypadPage: Equatable {
  /// The area the page scrolls in, or the page's place down to the window's end when nothing around it scrolls.
  let area: CGRect
  /// What is kept free at the end of `area`.
  let inset: CGFloat
  /// The page's own place, the added space counted, when nothing around it scrolls: there the space can move its end.
  var place: CGRect?

  /// How far `keyboard`, in the window's coordinates, covers the page beyond the room made for it. The keyboard's frame
  /// counts the bar above its keys.
  ///
  /// 0 for a keyboard that is not docked across the page (a floating or a split one), and while the page keeps no more
  /// free than `insetAtRest`, what it keeps without a keyboard: the app then avoids the keyboard itself.
  func shortage(under keyboard: CGRect, insetAtRest: CGFloat) -> CGFloat {
    let isDocked =
      keyboard.minX <= area.minX + 0.5 && keyboard.maxX >= area.maxX - 0.5
      && keyboard.maxY >= area.maxY - 0.5
    guard isDocked, inset > insetAtRest + 0.5 else { return 0 }
    return max(0, area.maxY - max(keyboard.minY, area.minY) - inset)
  }

  /// Whether `keyboard` lies over a part of the page.
  func isCovered(by keyboard: CGRect) -> Bool { area.intersects(keyboard) }
}

/// Finds out whether the space lifts the content of a page that nothing scrolls. Where the app holds the page's top, the
/// space only moves its end down, which the next read would take for a page that is short of more. The space is then
/// refused until the keyboard or the page's own place changes.
struct KeypadSpaceTrial {
  /// Where the page was, and under which keyboard, when no space was added.
  private var bare: (place: CGRect, keyboard: CGRect)?
  private var isRefused = false

  /// The space to add of the `needed` points, for a page at `place` with `added` points in it now.
  mutating func space(
    of needed: CGFloat, at place: CGRect, with added: CGFloat, under keyboard: CGRect
  ) -> CGFloat {
    guard added > 0 else {
      isRefused = isRefused && bare?.keyboard == keyboard && isBarePlace(place, with: 0)
      bare = (place, keyboard)
      return isRefused ? 0 : needed
    }
    // A page that iOS centres rises by half the space: from 2 points on that can't be taken for rounding.
    guard added >= 2, isBarePlace(place, with: added) else { return needed }
    isRefused = true
    bare?.keyboard = keyboard
    return 0
  }

  /// Whether the page at `place` starts where it did without the space, and is taller by just the `added` points.
  private func isBarePlace(_ place: CGRect, with added: CGFloat) -> Bool {
    guard let bare = bare?.place else { return false }
    return abs(place.minY - bare.minY) <= 0.5 && abs(place.height - added - bare.height) <= 0.5
  }
}

extension EnvironmentValues {
  /// Hears which field of the screen being drawn shows the bar; nil outside a screen view.
  @Entry var karnakKeypadRoom: KeypadRoom?
  /// The room of the one screen a sheet measures, which the sheet leaves out of its height; nil anywhere else.
  @Entry var karnakSheetKeypadRoom: KeypadRoom?
}

/// Adds `room` at the end of a screen's content. Around content that scrolls inside, it is the lists' safe area; in a
/// scroll view of the app it makes the content longer. The reader is outside it, so where nothing scrolls it reads a
/// page that the space made taller: ``KeypadSpaceTrial`` keeps the space from feeding itself there.
struct KeypadRoomSpace: ViewModifier {
  let room: KeypadRoom
  /// Whether the screen is in a window whose keyboard can be read.
  let isEnabled: Bool

  func body(content: Content) -> some View {
    content
      .safeAreaPadding(.bottom, room.height)
      .background {
        if isEnabled { KeypadRoomReader(room: room) }
      }
  }
}

/// Reads for `room` where the page it is behind ends and where the keyboard is.
private struct KeypadRoomReader: UIViewRepresentable {
  let room: KeypadRoom

  func makeUIView(context: Context) -> KeypadRoomReaderView {
    let view = KeypadRoomReaderView()
    view.isUserInteractionEnabled = false
    view.isAccessibilityElement = false
    return view
  }

  func updateUIView(_ view: KeypadRoomReaderView, context: Context) { view.follow(room) }
}

/// The view behind ``KeypadRoomReader``. It reads when the keyboard's frame or its own place changes, never as a person
/// types.
private final class KeypadRoomReaderView: UIView {
  private weak var room: KeypadRoom?
  /// The keyboard's frame in the screen's coordinates, as the last notification gave it.
  private var keyboard: CGRect?
  /// What the page keeps free at its end without a keyboard.
  private var insetAtRest: CGFloat = 0
  /// Whether the keyboard is on its way: its frame is then the one it goes to, and the page's room may be the old one.
  private var isKeyboardMoving = false
  private var trial = KeypadSpaceTrial()

  override init(frame: CGRect) {
    super.init(frame: frame)
    for name in [
      UIResponder.keyboardWillChangeFrameNotification,
      UIResponder.keyboardDidChangeFrameNotification,
    ] {
      NotificationCenter.default.addObserver(
        self, selector: #selector(keyboardChanged), name: name, object: nil)
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { nil }

  func follow(_ room: KeypadRoom) {
    guard self.room !== room else { return }
    self.room = room
    room.shortage = { [weak self] in self?.shortage() ?? 0 }
    room.readSoon()
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    room?.readSoon()
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    room?.readSoon()
  }

  @objc private func keyboardChanged(_ notification: Notification) {
    // The object is the screen the keyboard is on.
    if let screen = notification.object as? UIScreen, screen !== window?.screen { return }
    keyboard = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect
    isKeyboardMoving = notification.name == UIResponder.keyboardWillChangeFrameNotification
    room?.read()
  }

  private func shortage() -> CGFloat {
    guard let window, let page = page(in: window) else { return 0 }
    // The frame is the screen's: in Split View and Stage Manager the window starts elsewhere.
    let covering = keyboard.map { window.screen.coordinateSpace.convert($0, to: window) }
    guard let covering, page.isCovered(by: covering) else {
      if !isKeyboardMoving { insetAtRest = page.inset }
      return 0
    }
    let needed = page.shortage(under: covering, insetAtRest: insetAtRest)
    guard let place = page.place, let room else { return needed }
    return trial.space(of: needed, at: place, with: room.height, under: covering)
  }

  private func page(in window: UIWindow) -> KeypadPage? {
    var ancestor = superview
    while let view = ancestor {
      if let scroll = view as? UIScrollView {
        guard let area = scroll.superview?.convert(scroll.frame, to: window) else { return nil }
        return KeypadPage(area: area, inset: scroll.adjustedContentInset.bottom)
      }
      ancestor = view.superview
    }
    let place = convert(bounds, to: window)
    let end = window.bounds.maxY
    return KeypadPage(
      area: CGRect(
        x: place.minX, y: place.minY, width: place.width, height: max(0, end - place.minY)),
      inset: end - place.maxY, place: place)
  }
}
