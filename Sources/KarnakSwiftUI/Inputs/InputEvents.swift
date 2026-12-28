import Combine
import KarnakCore
import SwiftUI
import UIKit

/// What an input reports to its screen instance (`docs/renderer-contract.md`, Input events), addressed by the input
/// node's key. Fire-and-forget: the engine answers with trees and effects.
enum InputEvent {
  /// A `text_field`'s new text, or a `radio_group`'s or `select`'s picked option (`nil` clears the selection).
  case valueChange(NodeKey, String?)
  /// A `checkbox` or `switch` was toggled to this value.
  case checkedChange(NodeKey, Bool)
  /// A multiple `chip_group`'s or a `checkbox_group`'s selected option values, in the options' order.
  case selectionChange(NodeKey, [String])
  /// A `range_slider`'s lower and upper numbers.
  case rangeChange(NodeKey, lower: Double, upper: Double)
  /// The value a custom component writes as the form value its node edits (its `input` group, ADR 0051).
  case customValue(NodeKey, KarnakValue)
  /// Focus entered (`true`) or left (`false`) the input.
  case focusChange(NodeKey, Bool)
  /// The keyboard's action key was pressed on a `text_field`.
  case imeAction(NodeKey)
  /// The person opened the sheet of a `select` or a `checkbox_group`; sent each time it opens.
  case pickerOpen(NodeKey)
}

/// Where the inputs of the screen being drawn send their events: the root view's `onInput`. Inputs read it from the
/// environment, as clickable nodes read ``ActionSink``.
final class InputSink {
  /// The latest handler; the root view replaces it on every update.
  var handler: (InputEvent) -> Void

  /// Creates a sink that sends events to `handler`; the default drops them.
  init(handler: @escaping (InputEvent) -> Void = { _ in }) {
    self.handler = handler
  }

  /// Sends `event` to the screen instance.
  func send(_ event: InputEvent) {
    handler(event)
  }
}

/// The engine's `FocusRequest`s for one screen (`docs/renderer-contract.md`, Effects): the input whose key a request
/// names takes focus, which shows the keyboard for a text field. A request no input takes is dropped when the next tree
/// is shown, or, while the screen brings its input into view (``FocusReach``), when that ends, so a later input with
/// that key never takes a stale one.
final class InputFocus {
  /// The key the latest request names, until an input takes it.
  private(set) var pending: String?
  /// Whether the input that took the last request is a node of the page.
  private(set) var isTakenInPage = true
  /// Whether the screen is bringing the input of the waiting request into view: its row is drawn a few frames later,
  /// and a tree that comes meanwhile (the field left behind reports its blur) must not drop the request.
  private var isReaching = false
  /// How many moves there were, so the end of one that another replaced drops nothing.
  private var moveCount = 0
  /// Each request's key, as it comes; inputs drawn at the time hear it here.
  let requests = PassthroughSubject<String, Never>()
  /// The key of each input focus moves to, by a request or by the user, so every other input gives focus up: an
  /// input that can't take keyboard focus (a select, a radio group) still dismisses a text field's keyboard.
  let moves = PassthroughSubject<String, Never>()
  /// Asks the text input that has the focus to give it up, so the keyboard closes. Only text inputs hear it: a select
  /// or a radio group keeps its focus.
  let keyboardHides = PassthroughSubject<Void, Never>()
  /// The views behind the text inputs whose form closes the keyboard on a touch outside
  /// (``OutsideTouchProbeView``), so a tap on one of them is told from a tap elsewhere.
  let textInputs = NSHashTable<UIView>.weakObjects()
  /// The key of an input that took its request and is in view now (``inputShown(_:)``).
  let shown = PassthroughSubject<String, Never>()
  /// The key of the input focus moved to last, so an input can tell whether focus went elsewhere while it was
  /// sending an event (a `FocusRequest` the engine answered with at once).
  private(set) var latestMove: String?
  /// How many requests have come, so what closes the keyboard later can tell that one came since.
  private(set) var requestCount = 0
  /// The input of the latest move, when a person can type in it in the page, so a keyboard comes for it.
  private(set) var keyboardKey: String?

  /// Asks the input with `key` to take focus.
  func request(_ key: String) {
    requestCount += 1
    pending = key
    latestMove = key
    keyboardKey = nil
    requests.send(key)
    moves.send(key)
  }

  /// Tells the other inputs that the input with `key` has focus now.
  func moved(to key: String, opensKeyboard: Bool = false) {
    latestMove = key
    keyboardKey = opensKeyboard ? key : nil
    moves.send(key)
  }

  /// Takes the focus from every input, as the step they stood in was left: the keyboard closes.
  func leave() {
    expire()
    latestMove = nil
    keyboardKey = nil
    moves.send("")
  }

  /// Closes the keyboard (`HideKeyboard`): the text input that has the focus gives it up, a request still waiting for
  /// its input is dropped, and nothing happens when no text input has the focus.
  func hideKeyboard() {
    expire()
    // A field whose action key led here must not take its focus back.
    latestMove = nil
    keyboardHides.send()
  }

  /// Takes the waiting request if it names `key`: `true` once, for the input that takes focus. `inPage` is false for a
  /// field of the system's own, which no scroll of the page brings into view.
  func take(_ key: String, inPage: Bool = true) -> Bool {
    guard pending == key else { return false }
    pending = nil
    isTakenInPage = inPage
    return true
  }

  /// The next tree is shown: drops a request no input took, unless its input is being brought into view.
  func treeShown() {
    if !isReaching { pending = nil }
  }

  /// The screen brings the input of the latest request into view from now on, until ``reachEnded(_:)`` with the number
  /// this returns.
  func reachStarted() -> Int {
    isReaching = pending != nil
    moveCount += 1
    return moveCount
  }

  /// The move `number` ended: drops the request if no input took it and no later move started.
  func reachEnded(_ number: Int) {
    if number == moveCount { expire() }
  }

  /// The input `key` of a request is laid out in the window and in view. SwiftUI drops a focus given to a row that a lazy
  /// list is just putting back, without a word, so the input is asked again, unless focus went elsewhere since (#5129).
  func inputShown(_ key: String) {
    if latestMove == key { shown.send(key) }
  }

  /// Drops a request no input took.
  func expire() {
    isReaching = false
    pending = nil
  }
}

extension EnvironmentValues {
  /// The sink for the input events of the screen being drawn; outside a screen they are dropped.
  @Entry var karnakInputs = InputSink()
  /// The focus requests of the screen being drawn; outside a screen there are none.
  @Entry var karnakInputFocus = InputFocus()
}

extension View {
  /// Gives `focused` to the input with `key` whenever the screen's ``InputFocus`` asks for it, including a request
  /// that came before the input appeared, takes it away when focus moves to another input, and tells the others
  /// when the input takes focus itself. `opensKeyboard` for a text input.
  func takesFocusRequests(
    _ key: String, focus: InputFocus, focused: FocusState<Bool>.Binding, opensKeyboard: Bool = false
  ) -> some View {
    onReceive(focus.requests) { requested in
      if requested == key, focus.take(key) { focused.wrappedValue = true }
    }
    .onReceive(focus.shown) { shown in
      if shown == key { focused.wrappedValue = true }
    }
    .onReceive(focus.moves) { moved in
      if moved != key, focused.wrappedValue { focused.wrappedValue = false }
    }
    .onChange(of: focused.wrappedValue) { _, isFocused in
      if isFocused { focus.moved(to: key, opensKeyboard: opensKeyboard) }
    }
    .onAppear {
      if focus.take(key) { focused.wrappedValue = true }
    }
  }

  /// Has a text input give up its focus, and with it the keyboard, when the screen's ``InputFocus`` hides it.
  func hidesKeyboard(focus: InputFocus, focused: FocusState<Bool>.Binding) -> some View {
    onReceive(focus.keyboardHides) { if focused.wrappedValue { focused.wrappedValue = false } }
  }

  /// Sends `focusChange` for `key` each time `focused` flips.
  func reportsFocus(_ key: NodeKey, _ focused: Bool, to inputs: InputSink) -> some View {
    onChange(of: focused) { _, isFocused in inputs.send(.focusChange(key, isFocused)) }
  }
}
