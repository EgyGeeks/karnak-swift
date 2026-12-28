import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// Closes the keyboard of a text input on a touch outside it, where its form asks for that
/// (`docs/renderer-contract.md`, A touch outside the fields): a tap once the finger lifts, a scroll or a drag once it
/// passes the slop. The touch still does its job where it lands. A tap on another text input is left to that input,
/// which takes the focus itself, and a touch on the input that has the focus is no touch outside.
extension View {
  /// Watches for touches outside this text input while it has the focus, if its form asks for it (`isAsked`). A field
  /// of the system's own, which this view does not draw, `isElsewhere`: every touch on the screen is outside it.
  func hidesKeyboardOnOutsideTouch(
    _ isAsked: Bool, focus: InputFocus, focused: FocusState<Bool>.Binding, isElsewhere: Bool = false
  ) -> some View {
    background {
      if isAsked {
        OutsideTouchWatch(focus: focus, focused: focused, isElsewhere: isElsewhere)
          .accessibilityHidden(true)
      }
    }
  }
}

/// Reads what the watch needs of the environment, so only an input whose form asks for it does.
private struct OutsideTouchWatch: View {
  let focus: InputFocus
  let focused: FocusState<Bool>.Binding
  let isElsewhere: Bool
  @Environment(\.karnakScreenViewport) private var viewport

  var body: some View {
    OutsideTouchProbe(
      focus: focus, isFocused: focused.wrappedValue, isElsewhere: isElsewhere, viewport: viewport,
      closing: {
        let before = focus.requestCount
        return {
          // The focus may have moved on during the touch: another input's keyboard is not this one's to close. And the
          // button under the finger may have acted first: a request it led to, also one for this input, wins.
          if focused.wrappedValue, focus.requestCount == before { focus.hideKeyboard() }
        }
      })
  }
}

private struct OutsideTouchProbe: UIViewRepresentable {
  let focus: InputFocus
  let isFocused: Bool
  let isElsewhere: Bool
  let viewport: CGRect?
  let closing: () -> () -> Void

  func makeUIView(context: Context) -> OutsideTouchProbeView {
    let view = OutsideTouchProbeView()
    view.isUserInteractionEnabled = false
    view.isAccessibilityElement = false
    return view
  }

  func updateUIView(_ view: OutsideTouchProbeView, context: Context) {
    view.viewport = viewport
    view.recognizer.closing = closing
    view.stand(in: focus, isElsewhere: isElsewhere)
    view.isWatching = isFocused
  }

  static func dismantleUIView(_ view: OutsideTouchProbeView, coordinator: ()) {
    view.isWatching = false
    view.stand(in: nil)
  }
}

/// The view behind a text input, as large as its node: it tells where the input is, and holds the recognizer on the
/// view of the controller that shows the screen while the input has the focus.
final class OutsideTouchProbeView: UIView {
  let recognizer = OutsideTouchRecognizer()
  /// The part of the window the screen shows; a touch on the app's own views around it is not the screen's.
  var viewport: CGRect?
  /// Whether the input has the focus.
  var isWatching = false {
    didSet { if isWatching != oldValue { install() } }
  }
  /// The screen's focus, which knows the places of its text inputs.
  private var focus: InputFocus?
  /// Whether the input is one this view does not stand behind, a field of the system's own.
  private var isElsewhere = false

  override init(frame: CGRect) {
    super.init(frame: frame)
    recognizer.place = { [weak self] touch in self?.place(of: touch) ?? .ignored }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  /// Stands for a text input among those of `focus`; for one that `isElsewhere`, it only knows the others.
  func stand(in focus: InputFocus?, isElsewhere: Bool = false) {
    guard focus !== self.focus || isElsewhere != self.isElsewhere else { return }
    self.focus?.textInputs.remove(self)
    if !isElsewhere { focus?.textInputs.add(self) }
    self.focus = focus
    self.isElsewhere = isElsewhere
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    install()
  }

  private func install() {
    let host = isWatching && window != nil ? screenView : nil
    guard recognizer.view !== host else { return }
    recognizer.view?.removeGestureRecognizer(recognizer)
    host?.addGestureRecognizer(recognizer)
  }

  /// The view of the controller around this view, which every touch on the screen passes.
  private var screenView: UIView? {
    var responder = next
    while let current = responder {
      if let controller = current as? UIViewController { return controller.view }
      responder = current.next
    }
    return window
  }

  private func place(of touch: UITouch) -> OutsideTouchRecognizer.Place {
    let point = touch.location(in: nil)
    if let viewport, !viewport.contains(point) { return .ignored }
    let native = touch.view?.enclosingTextInput
    if holds(point) || native?.isFirstResponder == true { return .ignored }
    let isOnInput =
      native != nil
      || focus?.textInputs.allObjects.contains { ($0 as? Self)?.holds(point) == true } == true
    return isOnInput ? .otherInput : .elsewhere
  }

  /// Whether `point` of the window is on the part in sight of the input this view stands behind: a button bar over the
  /// rest of it, which a list has cut off, is outside.
  private func holds(_ point: CGPoint) -> Bool {
    !isElsewhere && focus != nil && convert(bounds, to: nil).contains(point)
      && visibleRectInWindow().contains(point)
  }
}

/// Follows one finger without ever recognizing, so it takes no touch from a button or a scroll view, and closes the
/// keyboard (``closing``) when the touch was one outside the input.
final class OutsideTouchRecognizer: UIGestureRecognizer {
  /// What a touch starts on.
  enum Place {
    /// Nothing that closes the keyboard: the input itself, or a view that is not the screen's.
    case ignored
    /// Another text input: a tap moves the focus there, a scroll closes the keyboard.
    case otherInput
    /// Anything else.
    case elsewhere
  }

  /// The finger this follows.
  private struct Followed {
    let touch: UITouch
    let start: CGPoint
    var place: Place
    let close: () -> Void
  }

  /// How far a finger moves before its touch is no tap, as a scroll view has it.
  static let slop: CGFloat = 10

  var place: (UITouch) -> Place = { _ in .ignored }
  /// Taken when a touch begins; what it returns closes the keyboard at the end of that touch.
  var closing: () -> () -> Void = { {} }
  /// Whether VoiceOver runs: a person who listens moves through the screen by touch and has not left the field.
  var voiceOverRuns: () -> Bool = { UIAccessibility.isVoiceOverRunning }
  private var followed: Followed?

  init() {
    super.init(target: nil, action: nil)
    cancelsTouchesInView = false
    delaysTouchesEnded = false
  }

  override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }

  /// A scroll view that starts to scroll would end this one before it sees the finger pass the slop.
  override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
    guard followed == nil, let touch = touches.first else { return }
    let isFinger = touch.type == .direct || touch.type == .pencil
    let place = isFinger && !voiceOverRuns() ? place(touch) : .ignored
    followed = Followed(
      touch: touch, start: touch.location(in: nil), place: place, close: closing())
  }

  override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
    guard let finger = followed, touches.contains(finger.touch), finger.place != .ignored else {
      return
    }
    let point = finger.touch.location(in: nil)
    let moved = hypot(point.x - finger.start.x, point.y - finger.start.y)
    guard moved > Self.slop else { return }
    followed?.place = .ignored
    finger.close()
  }

  override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
    guard let finger = followed, touches.contains(finger.touch) else { return }
    finish()
    if finger.place == .elsewhere { finger.close() }
  }

  override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
    guard let followed, touches.contains(followed.touch) else { return }
    finish()
  }

  override func reset() {
    super.reset()
    followed = nil
  }

  private func finish() {
    followed = nil
    state = .failed
  }
}

extension UIView {
  /// The native text input this view is or is in.
  fileprivate var enclosingTextInput: UIView? {
    var view: UIView? = self
    while let current = view {
      if current is UITextField || current is UITextView { return current }
      view = current.superview
    }
    return nil
  }
}
