import KarnakCore
import SwiftUI
import UIKit

extension EnvironmentValues {
  /// Brings a node of the screen being drawn into view by its key; nil outside a screen view.
  @Entry var karnakReach: ScreenReach?
}

/// A scrolling list on screen, which can scroll to one of its rows though the row was never drawn.
@MainActor
protocol ReachableList: AnyObject {
  /// Scrolls to the row whose subtree has the node `key`, at once and not animated; false when no row has it. A list a
  /// finger is moving stays with the finger.
  func scroll(toRowWith key: String) -> Bool
  /// Scrolls to the top of the list for a step that opens (``RowAnchors/showTop(isDrawn:)``).
  func showTop(isDrawn: Bool)
  /// Holds the list's rows in place again, without a move.
  func resume()
}

/// Brings a node of the screen into view by its key, also one in a row of a lazy list that is not drawn. The lists on
/// screen only register, and are searched when ``show(_:isDrawn:onEnd:)`` is called, never as a person types or scrolls.
/// The node itself is drawn with a ``ReachTarget``, whose probe moves the scroll views around it.
@Observable @MainActor
final class ScreenReach {
  /// The key being brought into view; nil most of the time.
  private(set) var target: String?
  /// Which move to ``target`` this is: another one draws another probe.
  private(set) var pass = 0

  /// How long a drawn node has to show its probe: the update that draws it comes with the next frame.
  private static let probeWait: Duration = .milliseconds(50)
  /// How long a row scrolled to has to be drawn. Then the reach ends, so a later scroll by hand is left alone.
  private static let rowWait: Duration = .milliseconds(500)

  @ObservationIgnored private var lists: [ObjectIdentifier: any ReachableList] = [:]
  @ObservationIgnored private var showing: Task<Void, Never>?
  @ObservationIgnored private var probe = Probe.due
  /// Whether the wait is over and the target stays only for its probe (``waitIsOver(canBeLate:)``).
  @ObservationIgnored fileprivate private(set) var isKept = false
  @ObservationIgnored private var onEnd: (() -> Void)?
  @ObservationIgnored private var onShown: (() -> Void)?
  /// The keyboard the system announced last.
  @ObservationIgnored fileprivate private(set) var keyboard: AnnouncedKeyboard?
  /// Whether the system said during this move that a keyboard came.
  @ObservationIgnored private var hasKeyboardCome = false
  @ObservationIgnored private var follow: KeyboardFollow?
  /// The input whose keyboard is still to come or to change; it draws a ``TapWatcher`` meanwhile.
  private(set) var tapped = TappedInput()
  /// Whether a keyboard is up: the input of a focus is then brought above it at once, too.
  @ObservationIgnored private var isKeyboardUp = false
  /// The frame of the keyboard that came last; nil once it goes.
  @ObservationIgnored private var frameThatCame: CGRect?

  /// How far the probe of the move is.
  private enum Probe {
    /// Not in the window yet.
    case due
    /// In the window: it moves the page once the layout that placed it ends.
    case inWindow
    /// It moved the page, or found the node in sight.
    case done
    /// None is to come: the node left the tree or the window.
    case gone
  }

  /// `list` is on screen.
  func register(_ list: any ReachableList) { lists[ObjectIdentifier(list)] = list }

  /// `list` left the screen.
  func unregister(_ list: any ReachableList) { lists[ObjectIdentifier(list)] = nil }

  /// Scrolls every list on screen to its top (``RowAnchors/showTop(isDrawn:)``).
  func showTop(isDrawn: Bool) {
    for list in lists.values { list.showTop(isDrawn: isDrawn) }
  }

  /// Has every list on screen hold its rows in place again.
  func resume() {
    for list in lists.values { list.resume() }
  }

  /// Brings the node `key` into view, without moving focus. A node whole in view, and a key no longer in the tree,
  /// move nothing.
  /// - Parameters:
  ///   - bringsKeyboard: Whether the node takes the focus, so the keyboard comes: it is then brought into view once more,
  ///     in the room above the keyboard.
  ///   - isDrawn: Whether the node turned out to be drawn, so no list is searched for its row.
  ///   - isInPage: Whether what is drawn is a node of the page. The system's search field is not, and has no probe.
  ///   - onShown: Called at most once, when the node is laid out in the window and in view.
  ///   - onEnd: Called once, when the node is in view, can't be shown, or another call takes over.
  func show(
    _ key: String, bringsKeyboard: Bool = false, isDrawn: @escaping () -> Bool = { false },
    isInPage: @escaping () -> Bool = { true }, onShown: (() -> Void)? = nil,
    onEnd: (() -> Void)? = nil
  ) {
    end()
    follow = bringsKeyboard ? KeyboardFollow(key: key) : nil
    self.onShown = onShown
    self.onEnd = onEnd
    probe = .due
    startPass(to: key)
    showing = Task { [weak self] in
      try? await Task.sleep(for: Self.probeWait)
      guard !Task.isCancelled, let self else { return }
      let isSeen = probe == .inWindow || probe == .done
      if !isSeen, !isDrawn(), lists.values.contains(where: { $0.scroll(toRowWith: key) }) {
        try? await Task.sleep(for: Self.rowWait)
        guard !Task.isCancelled else { return }
      }
      waitIsOver(canBeLate: isDrawn() && isInPage())
    }
  }

  /// Has the node `key` draw a probe of its own for the move that starts, so one of an earlier move counts no more.
  private func startPass(to key: String) {
    hasKeyboardCome = false
    isKept = false
    pass += 1
    target = key
  }

  /// The wait for the probe is over, and the move ends, unless its probe has work to do. One in the window does it next.
  /// One that is due is late when the node is drawn (`canBeLate`), as the first keyboard of an app keeps the main thread
  /// busy for longer than the wait: it comes with the next update. The request ends now, and the target stays for that
  /// probe alone: the move ends with it, or with ``release()``.
  private func waitIsOver(canBeLate: Bool) {
    let isLate = probe == .due && canBeLate && follow?.key == target
    guard probe == .inWindow || isLate else { return end() }
    showing = nil
    isKept = true
    endRequest()
  }

  /// Ends a kept move without moving anything: the person moves the page, the node or its screen is gone or covered,
  /// the focus went elsewhere, or the keyboard goes.
  func release() {
    guard isKept else { return }
    follow = nil
    end()
  }

  /// The node `key` left the tree or the window.
  fileprivate func nodeLeft(_ key: String) {
    guard key == target || key == follow?.key else { return }
    probe = .gone
    release()
  }

  /// Ends the move to `key`, if that is the one under way.
  func stop(_ key: String) {
    if target == key { end() }
  }

  /// The move is over: a probe of it that is still in the window moves nothing.
  private func end() {
    showing?.cancel()
    showing = nil
    isKept = false
    if target != nil { target = nil }
    onShown = nil
    endRequest()
  }

  private func endRequest() {
    let ended = onEnd
    onEnd = nil
    ended?()
  }

  /// Whether the move under way is still the one the probe `pass` of the node `key` was drawn for.
  fileprivate func isUnderWay(_ key: String, pass: Int) -> Bool {
    target == key && self.pass == pass
  }

  /// The probe of the target is in the window.
  fileprivate func reached() { probe = .inWindow }

  // MARK: The keyboard of a node that takes the focus

  /// `keyboard` is about to come, change or go. The node brought into view for the focus is brought there once more, in
  /// the room it leaves, unless something scrolled since.
  func keyboardWillChange(to keyboard: AnnouncedKeyboard) {
    self.keyboard = keyboard
    hasKeyboardCome = false
    guard let follow, follow.isCovered(by: keyboard) else { return }
    guard follow.isInPlace else {
      self.follow = nil
      return
    }
    showing?.cancel()
    if probe != .gone { probe = .due }
    startPass(to: follow.key)
    showing = Task { [weak self] in
      try? await Task.sleep(for: Self.probeWait)
      guard !Task.isCancelled, let self else { return }
      // The first pass found the node drawn. A keyboard that turned round since leaves nothing to wait for.
      waitIsOver(canBeLate: isFollowCovered)
    }
  }

  /// `keyboard` came, changed or went. Where it came, what scrolls from now on stays as it is.
  func keyboardDidChange(to keyboard: AnnouncedKeyboard) {
    self.keyboard = keyboard
    hasKeyboardCome = true
    endFollowOnceKeyboardCame()
    // One said again where it was is no change: the last look stays for the one that grows after it.
    let hasChanged = keyboard.frame != frameThatCame
    frameThatCame = keyboard.frame
    // A move still on its way to the input moves it in the room there is by then.
    if hasChanged, tapped.waiting != nil, let key = tapped.take(), !isMoving(to: key) { show(key) }
  }

  /// The keyboard is up.
  func keyboardDidShow() { isKeyboardUp = true }

  /// The keyboard goes: a move kept for it ends, and a tap on the same input opens it anew.
  func keyboardWillHide() {
    isKeyboardUp = false
    frameThatCame = nil
    tapped = TappedInput()
    release()
  }

  private func isMoving(to key: String) -> Bool {
    target == key && (probe == .due || probe == .inWindow)
  }

  private var isFollowCovered: Bool {
    guard let follow, let keyboard else { return false }
    return follow.isCovered(by: keyboard)
  }

  /// The node has its place above the keyboard once both came, the keyboard and the probe, whichever was first.
  private func endFollowOnceKeyboardCame() {
    let isProbeComing = target != nil && (probe == .due || probe == .inWindow)
    if hasKeyboardCome, !isProbeComing, isFollowCovered { follow = nil }
  }

  /// The person scrolled, or the screen is covered: the input tapped last is not brought into view any more.
  func dropTap() {
    if tapped.waiting != nil { tapped.drop() }
  }

  /// The focus moved to the input `key`: the keyboard to come is no other input's. `opensKeyboard` when a person can
  /// type in it, in the page.
  func focusMoved(to key: String, opensKeyboard: Bool) {
    tapped.focusMoved(to: key, opensKeyboard: opensKeyboard)
    if follow?.key != key { follow = nil }
    if target != key { release() }
    // The room above a keyboard that is up is known. One that still grows gets the last look of `tapped`.
    if opensKeyboard, isKeyboardUp, follow?.key != key { show(key, bringsKeyboard: true) }
  }

  /// The probe moved `scrolls`, the ones around the target, or found that they show it.
  fileprivate func moved(_ scrolls: [UIScrollView]) {
    probe = .done
    if follow?.key == target { follow?.moved(scrolls) }
    endFollowOnceKeyboardCame()
    let shown = onShown
    onShown = nil
    if isKept { end() }
    // Last: the keyboard it may open starts the next pass.
    shown?()
  }
}

/// Draws a probe behind the node `key` while the screen brings it into view, and nothing otherwise.
struct ReachTarget: ViewModifier {
  let key: String
  @Environment(\.karnakReach) private var reach
  @Environment(\.karnakKeypadRoom) private var keypadRoom

  func body(content: Content) -> some View {
    content.background {
      if let reach, reach.target == key {
        ReachProbe(reach: reach, key: key, pass: reach.pass, keypadRoom: keypadRoom).id(reach.pass)
      }
      if let reach, reach.tapped.waiting == key { TapWatcher(reach: reach) }
    }
    .onDisappear { reach?.nodeLeft(key) }
  }
}

/// A view as large as the node behind which it is drawn: once laid out in a window, it moves the scroll views around
/// it so the node shows.
private struct ReachProbe: UIViewRepresentable {
  let reach: ScreenReach
  let key: String
  let pass: Int
  let keypadRoom: KeypadRoom?

  func makeUIView(context: Context) -> ReachProbeView {
    let view = ReachProbeView(reach: reach, key: key, pass: pass)
    view.isUserInteractionEnabled = false
    view.isAccessibilityElement = false
    view.keypadRoom = keypadRoom
    return view
  }

  func updateUIView(_ view: ReachProbeView, context: Context) {}
}

/// The view behind ``ReachProbe``.
final class ReachProbeView: UIView {
  private weak var reach: ScreenReach?
  private let key: String
  private let pass: Int
  weak var keypadRoom: KeypadRoom?

  /// A probe of the node `key` for the move `pass` of `reach`, and for no other.
  init(reach: ScreenReach, key: String, pass: Int) {
    self.reach = reach
    self.key = key
    self.pass = pass
    super.init(frame: .zero)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { nil }

  /// The reach while its move is the one this probe was drawn for.
  private var currentReach: ScreenReach? {
    guard window != nil, let reach, reach.isUnderWay(key, pass: pass) else { return nil }
    return reach
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    guard let reach = currentReach else { return }
    reach.reached()
    // The layout that places this view ends first, as an offset changed in it is a change during a view update.
    DispatchQueue.main.async { [weak self] in self?.bringIntoView() }
  }

  /// Moves each vertical scroll view around this view, the innermost first. One a finger is on stays with the finger,
  /// and a late probe leaves a page alone that a person moves, or that still rolls from it. A move that ended or was
  /// replaced since this probe came to the window moves nothing.
  private func bringIntoView() {
    guard let reach = currentReach else { return }
    let scrolls = scrollsAround()
    if reach.isKept, scrolls.contains(where: Self.isMovedByAPerson) {
      reach.release()
      return
    }
    for scroll in scrolls where !scroll.isTracking { bringIntoView(in: scroll) }
    reach.moved(scrolls)
  }

  private func scrollsAround() -> [UIScrollView] {
    var scrolls: [UIScrollView] = []
    var ancestor = superview
    while let view = ancestor {
      if let scroll = view as? UIScrollView { scrolls.append(scroll) }
      ancestor = view.superview
    }
    return scrolls
  }

  private static func isMovedByAPerson(_ scroll: UIScrollView) -> Bool {
    scroll.isTracking || scroll.isDragging || scroll.isDecelerating
  }

  private func bringIntoView(in scroll: UIScrollView) {
    let insets = scroll.adjustedContentInset
    let place = ReachPlace(
      room: scroll.bounds.inset(by: insets), content: scroll.contentSize.height,
      keyboard: reach?.keyboard?.frame(in: scroll), keypadSpace: keypadRoom?.height ?? 0)
    guard let top = place.top(for: convert(bounds, to: scroll)) else { return }
    scroll.setContentOffset(
      CGPoint(x: scroll.contentOffset.x, y: top - insets.top), animated: false)
  }
}

extension NodeRenderers {
  /// Whether the node `key` is `node` or below it.
  static func holds(_ key: String, in node: ResolvedNode) -> Bool {
    var pending = [node]
    while let next = pending.popLast() {
      if next.key.value == key { return true }
      pending.append(contentsOf: children(of: next))
    }
    return false
  }
}
