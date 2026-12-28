import KarnakCore
import SwiftUI
import UIKit

extension ScreenModel {
  /// Where the steps of the screen's form stand; nil for a screen without steps.
  var steps: ResolvedSteps? {
    if case .content(let screen) = phase { screen.steps } else { nil }
  }

  /// What Back does while it is the form's (`docs/renderer-contract.md`, Steps of a form): opens the step before the open
  /// one, but ends first what is open over the step: the top entry of the screen's own detail pane, then a floating view
  /// that ends on Back. Nil while Back leaves the screen. A sheet or dialog covers the bar, so it needs nothing here.
  var stepBack: (@MainActor () -> Void)? {
    guard steps?.takesBack == true else { return nil }
    return { [weak self] in
      guard let self else { return }
      if let detail = effects.detail {
        detail.popTop()
      } else if let view = floatingEndedByBack {
        floatingDismissed(view.key, .back)
      } else {
        session?.stepBack()
      }
    }
  }

  /// The floating view Back ends now: the topmost one. A modal view is drawn over the others.
  private var floatingEndedByBack: ResolvedFloating? {
    guard case .content(let screen) = phase else { return nil }
    let views = screen.floating.filter(\.endsOnBack)
    return views.last(where: \.isModal) ?? views.last
  }
}

extension View {
  /// Hands the back of the stack entry this view is in to the steps of `model`'s form while they take it. Put it on an
  /// empty view of its own. A screen without steps gets nothing.
  func stepBacks(of model: ScreenModel?) -> some View {
    background {
      if let model, model.steps != nil { StepBackKeeper(stepBack: model.stepBack) }
    }
  }

  /// Has VoiceOver's escape gesture, on anything in this view, do what Back does while the steps of `model`'s form take
  /// it. At any other time the gesture goes on to what is around the view, as on every screen.
  func stepBackOnEscape(of model: ScreenModel) -> some View {
    // One type in both cases, so a step that opens keeps the identity of the views in it.
    modifier(
      model.stepBack.map { EmptyView().accessibilityAction(.escape, $0).modifier }
        ?? EmptyView().accessibilityAddTraits([]).modifier)
  }
}

/// Makes the back button of the navigation bar open the step before while `stepBack` is there, and turns the stack's
/// swipes back off, as they would show the screen below under the finger. It works on the `UINavigationController` that
/// shows the view, so on a `NavigationStack` of the SDK's or the app's and on a UIKit app's own stack alike. Only the
/// entry on screen changes its stack, and only what it changed is put back.
struct StepBackKeeper: UIViewControllerRepresentable {
  let stepBack: (@MainActor () -> Void)?

  func makeUIViewController(context: Context) -> KeeperController { KeeperController() }

  func updateUIViewController(_ controller: KeeperController, context: Context) {
    controller.stepBack = stepBack
    controller.fit()
  }

  static func dismantleUIViewController(_ controller: KeeperController, coordinator: ()) {
    controller.stepBack = nil
    controller.release()
  }

  final class KeeperController: UIViewController {
    var stepBack: (@MainActor () -> Void)?
    private var isShown = false
    /// The entry whose back button this keeper took.
    private weak var taken: UIViewController?
    /// The swipes this keeper turned off.
    private var swipes: [UIGestureRecognizer] = []

    override func loadView() {
      view = UIView()
      view.isUserInteractionEnabled = false
      view.isAccessibilityElement = false
    }

    override func viewDidAppear(_ animated: Bool) {
      super.viewDidAppear(animated)
      isShown = true
      fit()
    }

    override func viewWillDisappear(_ animated: Bool) {
      super.viewWillDisappear(animated)
      isShown = false
      // The entry shown next swipes as always; the button stays this entry's own.
      allowSwipes()
    }

    /// Fits the stack to ``stepBack`` once no transition runs: a swipe turned off under the finger would be cancelled.
    func fit() {
      guard stepBack != nil else { return release() }
      guard isShown, let (stack, entry) = stackEntry() else { return }
      if let transition = stack.transitionCoordinator {
        transition.animate(alongsideTransition: nil) { [weak self] _ in
          DispatchQueue.main.async { self?.fit() }
        }
        return
      }
      // UIKit would make up a back button on the first entry of a stack, which has none. A split view that expands on a
      // later step makes its pane's screen the first one: it goes off screen and comes back, so this runs again.
      let hasBack = entry !== stack.viewControllers.first
      if taken !== entry || !hasBack { giveButtonBack() }
      if taken == nil, hasBack {
        taken = entry
        entry.navigationItem.backAction = UIAction { [weak self, weak stack] _ in
          if let stepBack = self?.stepBack {
            stepBack()
          } else {
            stack?.popViewController(animated: true)
          }
        }
      }
      let running = stack.swipesBack.filter(\.isEnabled)
      for swipe in running { swipe.isEnabled = false }
      swipes += running
    }

    /// Gives the back button and the swipes back.
    func release() {
      giveButtonBack()
      allowSwipes()
    }

    private func giveButtonBack() {
      taken?.navigationItem.backAction = nil
      taken = nil
    }

    private func allowSwipes() {
      for swipe in swipes { swipe.isEnabled = true }
      swipes = []
    }

    /// The navigation controller that shows this view, and its entry the view is in.
    private func stackEntry() -> (UINavigationController, UIViewController)? {
      var entry: UIViewController = self
      while let parent = entry.parent {
        if let stack = parent as? UINavigationController { return (stack, entry) }
        entry = parent
      }
      return nil
    }
  }
}

extension UINavigationController {
  /// The gestures that go back in this stack: from the edge, and from anywhere on iOS 26.
  var swipesBack: [UIGestureRecognizer] {
    var swipes = [interactivePopGestureRecognizer]
    if #available(iOS 26, *) { swipes.append(interactiveContentPopGestureRecognizer) }
    return swipes.compactMap { $0 }
  }
}
