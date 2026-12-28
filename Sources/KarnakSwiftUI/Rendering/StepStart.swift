import KarnakCore
import SwiftUI
import UIKit

/// Shows a step of a form that a move opened (`docs/renderer-contract.md`, Steps of a form): the screen from its top,
/// and the focus on the step's heading, else on the step itself. One per screen instance; a screen whose forms have no
/// steps never opens one, and draws nothing for it.
@Observable @MainActor
final class StepStart {
  /// A step a move opened, numbered so that two alike in a row are two moves.
  struct Opened: Equatable {
    let number: Int
    let title: String?
    let heading: String?
  }

  /// What takes the focus.
  enum Target: Equatable {
    case heading(String)
    /// The step itself, which has no heading on screen, named by its title.
    case step(title: String)
  }

  /// The step that opened last.
  private(set) var opened: Opened?
  /// What has the focus of ``opened``, or is about to get it; nil once the focus went elsewhere.
  private(set) var target: Target?

  /// The lists on screen, and what holds the rows of the host's own scroll view: set while the screen is drawn.
  @ObservationIgnored weak var reach: ScreenReach?
  @ObservationIgnored weak var page: RowAnchors?
  /// A view of the screen, by which UIKit finds what has the keyboard's focus.
  @ObservationIgnored fileprivate(set) weak var view: UIView?
  @ObservationIgnored private var count = 0
  @ObservationIgnored private var movesFocus = false
  @ObservationIgnored private let screenChanged: @MainActor () -> Void

  /// - Parameter screenChanged: Has the screen reader start over on the screen; tests count it.
  init(
    screenChanged: @escaping @MainActor () -> Void = {
      AccessibilityNotification.ScreenChanged().post()
    }
  ) {
    self.screenChanged = screenChanged
  }

  /// A move opened `step`, whose tree is about to be drawn: the old rows let go and the screen goes to its top, so the
  /// step is there from its first frame.
  func open(_ step: StepOpenedValue) {
    count += 1
    target = nil
    movesFocus = true
    showTop(isDrawn: false)
    opened = Opened(number: count, title: step.title, heading: step.heading)
  }

  /// The step `number` is drawn, in `screen`. Goes to the top again, as its layout may have moved the scroll, then
  /// moves the focus.
  func drawn(_ number: Int, in screen: ResolvedScreen) {
    guard let opened, opened.number == number else { return }
    guard movesFocus else { return resume() }
    movesFocus = false
    showTop(isDrawn: true)
    let heading = opened.heading.flatMap { key in
      screen.root.map { NodeRenderers.holds(key, in: $0) } == true ? key : nil
    }
    if let heading {
      reach?.show(heading)
      target = .heading(heading)
    } else if let title = opened.title {
      target = .step(title: title)
    } else {
      // Nothing names the step: the screen reader starts over on the changed screen.
      screenChanged()
    }
  }

  /// An input takes the focus the step would have had, and is brought into view where it stands.
  func yieldFocus() {
    movesFocus = false
    if target != nil { target = nil }
  }

  /// The focus left the step `number`: it is no stop of the keyboard or the screen reader anymore.
  func left(_ number: Int) {
    if opened?.number == number { target = nil }
  }

  /// The instance is gone.
  func reset() {
    yieldFocus()
    resume()
    opened = nil
  }

  /// Whether anything in the window has the focus of a hardware keyboard.
  var windowHasKeyboardFocus: Bool {
    view.flatMap { UIFocusSystem.focusSystem(for: $0) }?.focusedItem != nil
  }

  private func showTop(isDrawn: Bool) {
    reach?.showTop(isDrawn: isDrawn)
    page?.showTop(isDrawn: isDrawn)
  }

  private func resume() {
    reach?.resume()
    page?.resume()
  }
}

extension EnvironmentValues {
  /// The steps that open in the screen being drawn; nil for a screen without steps.
  @Entry var karnakStepStart: StepStart?
}

/// Follows the steps that open in `screen`, and draws the element that stands for a step without a heading.
struct StepStartView: View {
  let start: StepStart
  let screen: ResolvedScreen
  let reach: ScreenReach
  @Environment(\.karnakRowAnchors) private var page

  var body: some View {
    let number = start.opened?.number
    ZStack {
      if let number, case .step(let title) = start.target {
        // Its own for each step, so two such steps in a row are two moves of the focus.
        Color.clear
          .accessibilityElement()
          .accessibilityLabel(title)
          .modifier(StepFocus(start: start, number: number))
          .id(number)
      }
    }
    .frame(maxWidth: .infinity)
    .frame(height: 1)
    .background { StepStartProbe(start: start) }
    .allowsHitTesting(false)
    .onAppear {
      start.reach = reach
      start.page = page
    }
    .onChange(of: number, initial: true) {
      guard let number else { return }
      // The layout that draws the step ends first.
      DispatchQueue.main.async { start.drawn(number, in: screen) }
    }
  }
}

/// Gives `start` a view of its screen.
private struct StepStartProbe: UIViewRepresentable {
  let start: StepStart

  func makeUIView(context: Context) -> UIView {
    let view = UIView()
    view.isUserInteractionEnabled = false
    view.isAccessibilityElement = false
    start.view = view
    return view
  }

  func updateUIView(_ view: UIView, context: Context) { start.view = view }
}

/// Gives the focus of the screen reader and of the keyboard to the view while it stands for the step `number`; nil
/// takes neither, so the view is no stop of the Tab key at any other time.
struct StepFocus: ViewModifier {
  /// How long the focus has to arrive: without a screen reader or a keyboard it never does.
  private static let arrival: Duration = .seconds(1)

  let start: StepStart
  let number: Int?
  @AccessibilityFocusState private var isRead: Bool
  @FocusState private var hasKeyboard: Bool

  func body(content: Content) -> some View {
    content
      .focusable(number != nil)
      .focused($hasKeyboard)
      .focusEffectDisabled(number != nil)
      .accessibilityFocused($isRead)
      .task(id: number) {
        guard let number else { return }
        isRead = true
        hasKeyboard = true
        try? await Task.sleep(for: Self.arrival)
        if !Task.isCancelled, !hasFocus { start.left(number) }
      }
      .onChange(of: [isRead, hasKeyboard]) { had, _ in
        if had.contains(true), !hasFocus, let number { start.left(number) }
      }
  }

  /// SwiftUI says that a view it was told to focus has the keyboard's focus, also where nothing has any: UIKit knows.
  private var hasFocus: Bool { isRead || (hasKeyboard && start.windowHasKeyboardFocus) }
}

/// Lets the heading `key` take the focus of a step that opens, on a screen whose form has steps.
private struct StepHeading: ViewModifier {
  let key: String
  @Environment(\.karnakStepStart) private var start

  func body(content: Content) -> some View {
    if let start {
      let isTarget = start.target == .heading(key)
      content.modifier(StepFocus(start: start, number: isTarget ? start.opened?.number : nil))
    } else {
      content
    }
  }
}

extension View {
  /// Lets `node` take the focus of a step that opens when it is a heading; any other node is left as it is.
  @ViewBuilder
  func stepHeading(_ node: ResolvedNode) -> some View {
    if node.semantics.role == .heading {
      modifier(StepHeading(key: node.key.value))
    } else {
      self
    }
  }
}
