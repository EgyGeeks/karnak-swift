import Combine
import SwiftUI
import UIKit

/// Brings the input a `FocusRequest` names into view (`docs/renderer-contract.md`, Effects). One in a row the lazy list
/// has not drawn hears nothing, so the list scrolls there first and the input takes the waiting request as it appears.
/// A request whose input is not drawn by the end of the move is dropped. An input that took its request before it was in
/// the window is asked once more when it is in view (``InputFocus/inputShown(_:)``). The keyboard the input opens is
/// announced after the move, so the input is brought into view once more then, in the room above it (#5077). A text input a
/// person taps, or one a request focused, is brought into view when its keyboard has come (``TappedInput``),
/// and at once when one is up, then once more when that one changes (#5156).
struct FocusReach: ViewModifier {
  let focus: InputFocus
  let reach: ScreenReach
  @Environment(\.karnakStandsStill) private var isCovered

  func body(content: Content) -> some View {
    content
      .onChange(of: isCovered) {
        guard isCovered else { return }
        reach.release()
        reach.dropTap()
      }
      .onReceive(
        NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)
      ) { _ in reach.keyboardWillHide() }
      .onReceive(
        NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)
      ) { _ in reach.keyboardDidShow() }
      .onReceive(focus.requests) { bring($0) }
      // A request that came before the screen was drawn: the `autofocus` of a screen that opens.
      .onAppear { if let key = focus.pending { bring(key) } }
      .onReceive(focus.moves) {
        reach.focusMoved(to: $0, opensKeyboard: focus.keyboardKey == $0)
      }
      .onReceive(Self.every(UIResponder.keyboardWillChangeFrameNotification)) {
        reach.keyboardWillChange(to: $0)
      }
      .onReceive(Self.every(UIResponder.keyboardDidChangeFrameNotification)) {
        reach.keyboardDidChange(to: $0)
      }
  }

  private static func every(_ name: Notification.Name) -> some Publisher<AnnouncedKeyboard, Never> {
    NotificationCenter.default.publisher(for: name).compactMap(AnnouncedKeyboard.init)
  }

  private func bring(_ key: String) {
    let move = focus.reachStarted()
    reach.show(
      key, bringsKeyboard: true, isDrawn: { [focus] in focus.pending != key },
      isInPage: { [focus] in focus.isTakenInPage },
      onShown: { [focus] in focus.inputShown(key) },
      onEnd: { [focus] in focus.reachEnded(move) })
  }
}
