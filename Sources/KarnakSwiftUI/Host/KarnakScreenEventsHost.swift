import SwiftUI

/// Hears the client's ``KarnakScreenEvent``s for the host's `onScreen` hook. The subscription is
/// made when the host is created, not when it appears: a child screen appears (and opens) before
/// its parents, and its first event must not be missed. Nothing is subscribed, and the client's
/// graph is not built, when the host gave no hook.
struct KarnakScreenEventsHost: ViewModifier {
  @StateObject private var model: KarnakScreenEventsModel
  private let client: KarnakSwiftClient
  private let onScreen: (@MainActor (KarnakScreenEvent) -> Void)?

  init(client: KarnakSwiftClient, onScreen: (@MainActor (KarnakScreenEvent) -> Void)?) {
    _model = StateObject(
      wrappedValue: KarnakScreenEventsModel(client: client, first: onScreen))
    self.client = client
    self.onScreen = onScreen
  }

  func body(content: Content) -> some View {
    // The latest closure is the one called: a view that draws again hands over its newer hook.
    model.follow(client, hook: onScreen)
    // The body must put a modifier on the content. Observed on iOS 27.2: SwiftUI did not call a body that
    // returned the content alone, so the model was never made and the hook heard nothing (#3584).
    return content.onChange(of: ObjectIdentifier(client)) {
      model.follow(client, hook: onScreen)
    }
  }
}

/// The subscription and the latest hook of a ``KarnakScreenEventsHost``.
@MainActor
final class KarnakScreenEventsModel: ObservableObject {
  private var hook: (@MainActor (KarnakScreenEvent) -> Void)?
  private var client: KarnakSwiftClient
  private var watch: KarnakScreenWatch?

  init(client: KarnakSwiftClient, first: (@MainActor (KarnakScreenEvent) -> Void)?) {
    self.client = client
    hook = first
    subscribe()
  }

  /// The latest closure is the one called, a host handed another client hears that one, and a host
  /// given its first hook later starts to hear.
  func follow(_ client: KarnakSwiftClient, hook: (@MainActor (KarnakScreenEvent) -> Void)?) {
    self.hook = hook
    if client !== self.client {
      watch?.cancel()
      watch = nil
      self.client = client
    }
    subscribe()
  }

  private func subscribe() {
    guard hook != nil, watch == nil else { return }
    watch = client.navigator.observeScreens { [weak self] event in
      self?.hook?(event)
    }
  }
}
