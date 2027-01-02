import Foundation
import KarnakCore

/// One entry of a contained stack: the model that follows a Karnak screen's instance, or the
/// native route the app draws.
struct OverlayEntry: Identifiable {
  let id: String
  /// The model of a Karnak screen; nil for a native route.
  let model: ScreenModel?
  /// The native route of a flow step; nil for a Karnak screen.
  let route: KarnakRouteTarget?
  /// The params the entry was opened with, JSON host values.
  var params: [String: Any] = [:]
}

/// Follows the contained stack of one overlay (`docs/renderer-contract.md`, Contained stacks): the
/// entries to draw, bottom first, and the user's ways out. The engine owns the stack and closes
/// every entry's screen, so this model only listens, draws and reports dismissals.
@MainActor
final class OverlayModel: ObservableObject, Identifiable {
  let id: String
  /// ``KarnakPresentation/sheet``, ``KarnakPresentation/modal`` or ``KarnakPresentation/detail``.
  let presentation: KarnakPresentation
  /// The background of a sheet (``OverlayRequest/surface``).
  let surface: Int32?
  @Published private(set) var entries: [OverlayEntry] = []
  /// Whether the overlay is still opening. The second tap of a double tap on the button that opened a sheet lands
  /// outside the sheet, so no touch closes it until then. It is a time from the start and not the end of the animation,
  /// which can be off.
  @Published private(set) var isOpening = true
  /// Called when the stack has no entry left: the overlay is over, however it ended.
  var onEnded: () -> Void = {}

  /// Whether a swipe down and a tap outside leave the sheet open now: ``OverlayRequest/staysOpen``, only while the top
  /// screen shows its content. One that loads or failed has no button to close the sheet.
  var isHeldOpen: Bool {
    guard staysOpen, case .content? = entries.last?.model?.phase else { return false }
    return true
  }

  private let openingTime: Duration
  private let staysOpen: Bool
  private let stack: any StackSession
  private let endedByRenderer: Bool
  private let makeModel: @MainActor (any ScreenSession) -> ScreenModel
  private var models: [String: ScreenModel] = [:]
  /// The environment of the container the stack is drawn in; nil until that is measured.
  private var environment: ScreenEnvironment?
  /// How a pushed detail pane gets its color mode and direction; nil until it is pushed.
  private var pushedAppearance: PushedAppearance?
  private var stopObserving: (() -> Void)?

  /// - Parameter openingTime: How long the overlay counts as opening (``isOpening``).
  init(
    _ request: OverlayRequest, openingTime: Duration = .milliseconds(500),
    makeModel: @escaping @MainActor (any ScreenSession) -> ScreenModel
  ) {
    self.openingTime = openingTime
    id = request.id
    presentation = request.presentation
    surface = request.surface
    staysOpen = request.staysOpen
    stack = request.stack
    endedByRenderer = request.endedByRenderer
    self.makeModel = makeModel
  }

  /// Starts listening to the stack. The entries are there before this returns on the main thread.
  func start() {
    stopObserving = stack.observe { [weak self] sessions in
      self?.receive(sessions)
    }
    Task { [weak self, openingTime] in
      try? await Task.sleep(for: openingTime)
      self?.isOpening = false
    }
  }

  /// Stops listening and following the screens. The engine closes them, or, for a stack it scoped to no screen
  /// (``OverlayRequest/endedByRenderer``), this ends it first.
  func stop() {
    if endedByRenderer { entries.first.map { stack.entryRemoved($0.id) } }
    stopObserving?()
    stopObserving = nil
    for model in models.values { model.stop() }
    models = [:]
  }

  /// Gives the entries' screens the host's latest hooks.
  func updateHostCallbacks(_ callbacks: KarnakHostCallbacks) {
    for entry in entries { entry.model?.updateHostCallbacks(callbacks) }
  }

  /// Resolves the entries' screens for the container they are drawn in, not for the screen that opened them. A screen
  /// pushed later starts with `environment`.
  func setEnvironment(_ environment: ScreenEnvironment) {
    self.environment = environment
    for entry in entries { entry.model?.setEnvironment(environment) }
  }

  /// Resolves the screens of a pushed detail pane for the level `depth` entries above its first, which inherits the
  /// color mode and the direction of `stack`, with `opener` the environment of the screen that opened the pane. Only the
  /// top level is heard once the pane is pushed: one below it is covered, and what it inherits may be old.
  func setPushedEnvironment(opener: ScreenEnvironment, stack: ScreenEnvironment, depth: Int) {
    guard pushedAppearance == nil || entries.count == depth + 1 else { return }
    var appearance = pushedAppearance ?? PushedAppearance()
    setEnvironment(appearance.environment(opener: opener, stack: stack))
    pushedAppearance = appearance
  }

  /// The pane is about to be pushed over the screen it was beside, whose color mode and direction are up to date: they
  /// are compared with the stack's again.
  func willPushFromBeside() {
    pushedAppearance = nil
  }

  /// The user swiped the sheet down: the whole overlay goes.
  func dismissedByUser() {
    entries.first.map { stack.entryRemoved($0.id) }
  }

  /// The user popped to `count` entries (the system back, a swipe from the edge).
  func popped(toCount count: Int) {
    guard count >= 1, entries.count > count else { return }
    stack.entryRemoved(entries[count].id)
  }

  /// Ends the top entry, and with the first one the whole overlay.
  func popTop() {
    entries.last.map { stack.entryRemoved($0.id) }
  }

  private func receive(_ sessions: [StackEntrySession]) {
    let ids = Set(sessions.map(\.id))
    for (id, model) in models where !ids.contains(id) {
      model.stop()
      models[id] = nil
    }
    entries = sessions.map { session in
      guard let screen = session.screen else {
        return OverlayEntry(id: session.id, model: nil, route: session.route)
      }
      let model = models[session.id] ?? open(screen)
      models[session.id] = model
      return OverlayEntry(id: session.id, model: model, route: nil, params: session.params)
    }
    if sessions.isEmpty { onEnded() }
  }

  private func open(_ screen: any ScreenSession) -> ScreenModel {
    let model = makeModel(screen)
    if let environment { model.setEnvironment(environment) }
    return model
  }
}
