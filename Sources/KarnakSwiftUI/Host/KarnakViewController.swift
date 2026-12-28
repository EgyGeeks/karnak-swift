import SwiftUI
import UIKit

/// A full Karnak screen for UIKit hosts (`docs/integration.md`, Placing Karnak): a
/// `UIHostingController` around a ``KarnakScreen`` with the client and hooks already applied.
/// Push it, present it or embed it as a child like any view controller.
///
/// ```swift
/// let home = KarnakViewController(client: karnak, screenId: "home", params: ["city": "cairo"]) { screenId, params in
///   navigationController?.pushViewController(KarnakViewController(client: karnak, screenId: screenId, params: params), animated: true)
/// }
/// ```
public final class KarnakViewController: UIHostingController<AnyView> {
  private final class StepBack {
    var action: (@MainActor () -> Void)?
  }

  private let formBack: StepBack

  /// What a back button of your own does while Back belongs to the steps of the screen's form: run it instead of popping
  /// the controller. `nil` while Back leaves the screen (``KarnakScreen/onStepBack(_:)``). The navigation bar's own back
  /// button needs nothing from you.
  public var stepBack: (@MainActor () -> Void)? { formBack.action }

  /// Creates a controller showing `screenId` with `params`, loaded through `client`, with the
  /// default loading and error views. Images load through `imageLoader`, or through the built-in
  /// loader when it is nil (``SwiftUI/View/karnakImageLoader(_:)``). `entryId` binds the screen to
  /// the entry of a ``KarnakNavigation/open(entryId:target:params:presentation:)`` request and
  /// `onFinish` hears how it ended, as in ``KarnakScreen``. A `KarnakNavigationCoordinator` makes
  /// these controllers for you. The hooks are those of
  /// ``SwiftUI/View/karnakHost(_:onNavigate:onOpenUrl:onCustom:onTrack:onDismiss:onOpenScreen:onNavigation:onScreen:overlays:)``.
  public init(
    client: KarnakSwiftClient,
    screenId: String,
    params: [String: Any] = [:],
    imageLoader: (any KarnakImageLoader)? = nil,
    onNavigate: ((_ route: String, _ params: [String: Any]) -> Void)? = nil,
    onOpenUrl: ((_ url: URL) -> Void)? = nil,
    onCustom: ((_ type: String, _ params: [String: Any]) -> Void)? = nil,
    onTrack: ((_ event: String, _ properties: [String: Any]) -> Void)? = nil,
    onDismiss: (() -> Void)? = nil,
    onOpenScreen: ((_ screenId: String, _ params: [String: Any]) -> Void)? = nil,
    onNavigation: ((_ request: KarnakNavigation) -> Void)? = nil,
    onScreen: (@MainActor (_ event: KarnakScreenEvent) -> Void)? = nil,
    overlays: KarnakOverlays = .sdk,
    entryId: String? = nil,
    onFinish: ((_ outcome: String, _ result: [String: Any]) -> Void)? = nil
  ) {
    let back = StepBack()
    formBack = back
    let screen = KarnakScreen(screenId, params: params, entryId: entryId, onFinish: onFinish)
      .onStepBack { back.action = $0 }
      .karnakHost(
        client, onNavigate: onNavigate, onOpenUrl: onOpenUrl, onCustom: onCustom, onTrack: onTrack,
        onDismiss: onDismiss, onOpenScreen: onOpenScreen, onNavigation: onNavigation,
        onScreen: onScreen, overlays: overlays)
    // Without a loader the environment default stays lazy: the shared built-in loader is only
    // created when an image first renders.
    super.init(
      rootView: imageLoader.map { AnyView(screen.karnakImageLoader($0)) } ?? AnyView(screen))
  }

  /// Storyboards can't create this controller; use ``init(client:screenId:params:imageLoader:onNavigate:onOpenUrl:onCustom:onTrack:onDismiss:onOpenScreen:onNavigation:onScreen:overlays:entryId:onFinish:)``.
  @available(*, unavailable)
  @MainActor required dynamic init?(coder aDecoder: NSCoder) {
    nil
  }
}
