import Foundation
import KarnakCore

/// What to open: a screen id, the host's params as it wrote them and where it is drawn.
struct ScreenRequest {
  let screenId: String
  let params: [String: Any]
  let environment: ScreenEnvironment
  /// The host-stack entry the screen is, when it has one: its `back` and `finish` act on it.
  var entry: ScreenEntry?
}

/// A screen that is an entry of a stack, for the engine to tell `back` and `finish` apart from
/// the screens of the host's own.
struct ScreenEntry {
  let id: String
  /// Who hears how the entry ended, once; nil when nobody waits.
  var receiver: ((_ outcome: String, _ result: [String: Any]) -> Void)?

  init(id: String, receiver: ((_ outcome: String, _ result: [String: Any]) -> Void)? = nil) {
    self.id = id
    self.receiver = receiver
  }
}

/// One open screen as the views use it: the part of the engine's `ScreenController` they need,
/// so tests drive the views with a fake instead of a server.
@MainActor
protocol ScreenSession: AnyObject {
  /// Calls `listener` with the current state now and with every new one, on the main thread,
  /// until the returned function is called.
  func observe(_ listener: @escaping (ScreenState) -> Void) -> () -> Void
  /// Loads the screen again, as a retry does.
  func refresh()
  /// The sign-in placeholder's button of a locked screen was pressed: asks the app to sign in again
  /// (`ScreenController.askSignIn`).
  func askSignIn()
  /// Whether ``goBack()`` leads somewhere (`ScreenController.canGoBack`).
  var canGoBack: Bool { get }
  /// The person asked to leave the screen: runs a plain `back` of it (`ScreenController.goBack`).
  func goBack()
  /// The person used the platform's Back while it is the form's (`ScreenSteps.stepBack`): opens the step before the open
  /// one, or ends the move that waits.
  func stepBack()
  /// Resolves the current content again for `environment`.
  func setEnvironment(_ environment: ScreenEnvironment)
  /// Reports that the node or link run with `handle` was activated.
  func click(_ handle: ActionHandle)
  /// Reports that the node whose `actions.appear` is `handle` is at least half visible.
  func appear(_ handle: ActionHandle)
  /// Reports that the node whose `layout.onNear` is `handle` is near the viewport; safe to repeat.
  func near(_ handle: ActionHandle)
  /// Reports the settled `event` of the node whose trigger is `handle` (`pageChange`), raised on the tree of
  /// `generation`, and whether a person caused it.
  func event(_ handle: ActionHandle, payload: KarnakValue, byUser: Bool, generation: Int64)
  /// The input `key` now holds the text or the picked option `value` (`nil`: no selection).
  func valueChange(_ key: NodeKey, _ value: String?)
  /// The checkbox or switch `key` was toggled to `checked`: the Boolean `valueChange`, named apart for Swift.
  func checkedChange(_ key: NodeKey, _ checked: Bool)
  /// The multiple chip group `key` now has the option `values` selected, in the options' order (an array `valueChange`).
  func selectionChange(_ key: NodeKey, _ values: [String])
  /// The range slider `key` now holds `lower` to `upper` (an array of two numbers `valueChange`).
  func rangeChange(_ key: NodeKey, lower: Double, upper: Double)
  /// The custom node `key` now holds `value`, the form value its host component wrote (ADR 0051).
  func customValueChange(_ key: NodeKey, _ value: KarnakValue)
  /// Focus entered (`true`) or left (`false`) the input `key`.
  func focusChange(_ key: NodeKey, _ focused: Bool)
  /// The keyboard's action key was pressed on the text field `key`.
  func imeAction(_ key: NodeKey)
  /// The person opened the sheet of the select `key`; a source that waits for it is asked now.
  func pickerOpen(_ key: NodeKey)
  /// Sets the hooks that answer the screen's host actions.
  func setHostActions(_ actions: HostActions)
  /// Calls `listener` with each of the instance's effects, on the main thread, until the
  /// returned function is called. Effects are one-shot and wait while nothing listens.
  func observeEffects(_ listener: @escaping (EffectRequest) -> Void) -> () -> Void
  /// A button of the dialog `effectId` was activated.
  func dialogButton(_ effectId: String, _ choice: DialogChoice)
  /// The toast or dialog `effectId` is off screen for any reason: sent once, after a
  /// dialog's ``dialogButton(_:_:)``.
  func effectDismissed(_ effectId: String)
  /// The floating view `key` (`ResolvedFloating.key`) ended for `reason`, which the renderer decided: its timer ran out,
  /// the person swiped it or tapped outside it, or its anchor left the screen (ADR 0038, D7). A key that is no longer
  /// shown is ignored, so a late report is harmless.
  func floatingDismissed(_ key: String, _ reason: FloatingDismissReason)
  /// Tells the instance whether its screen is in the foreground: with `false` it stops its data
  /// streams and keeps their values, with `true` they start again (`ScreenController.setForeground`).
  func setForeground(_ foreground: Bool)
  /// The form state the person typed, as text for the host's saved state, or nil when there is nothing to save
  /// (`ScreenController.saveState`).
  func saveState() -> String?
  /// Restores `saved`, text an earlier instance's ``saveState()`` gave, into this new instance of the same screen
  /// and params; call it once, right after the instance opens (`ScreenController.restoreState`).
  func restoreState(_ saved: String)
  /// Stops the instance's work.
  func close()
  /// The id of the screen the instance shows, when it is one; it picks the instance's loading and
  /// error views.
  var screenId: String? { get }
}

extension ScreenSession {
  // Instances without inputs (fakes, previews) take none.
  func valueChange(_ key: NodeKey, _ value: String?) {}
  func checkedChange(_ key: NodeKey, _ checked: Bool) {}
  func selectionChange(_ key: NodeKey, _ values: [String]) {}
  func rangeChange(_ key: NodeKey, lower: Double, upper: Double) {}
  func customValueChange(_ key: NodeKey, _ value: KarnakValue) {}
  func focusChange(_ key: NodeKey, _ focused: Bool) {}
  func imeAction(_ key: NodeKey) {}
  func pickerOpen(_ key: NodeKey) {}
  func saveState() -> String? { nil }
  func restoreState(_ saved: String) {}
  func floatingDismissed(_ key: String, _ reason: FloatingDismissReason) {}
  // Instances that never lock (fakes, previews) ask nothing.
  func askSignIn() {}
  // Instances outside a stack (fakes, previews) have no way back.
  var canGoBack: Bool { false }
  func goBack() {}
  // Instances without steps (fakes, previews) have no step before.
  func stepBack() {}
  // Instances without data boundaries (fakes, previews) start no sources.
  func near(_ handle: ActionHandle) {}

  /// Sends one input event to the instance.
  func input(_ event: InputEvent) {
    switch event {
    case .valueChange(let key, let value): valueChange(key, value)
    case .checkedChange(let key, let checked): checkedChange(key, checked)
    case .selectionChange(let key, let values): selectionChange(key, values)
    case .rangeChange(let key, let lower, let upper): rangeChange(key, lower: lower, upper: upper)
    case .customValue(let key, let value): customValueChange(key, value)
    case .focusChange(let key, let focused): focusChange(key, focused)
    case .imeAction(let key): imeAction(key)
    case .pickerOpen(let key): pickerOpen(key)
    }
  }
}

/// Opens screens: the client, or a fake in tests.
@MainActor
protocol ScreenOpening: HostStackOpener {
  /// Starts loading the requested screen. Throws for developer misuse in debug, such as params
  /// that aren't JSON values.
  func openScreen(_ request: ScreenRequest) throws -> ScreenSession
  /// Places a flow in a container the app draws (``KarnakFlow``). Nil, logged, when the client has
  /// no flows module.
  func openFlow(_ request: FlowRequest) throws -> (any FlowSession)?
  /// Whether the entry `entryId` belongs to a flow that is not running: the host restored it
  /// with its back stack after process death, and the flow instance died (ADR 0017, D13).
  func isOrphanedFlowEntry(_ entryId: String) -> Bool
  /// What tells this opener's saved state from another's in the same app: its server and client key.
  var savedStateScope: String { get }
  /// Reopens a detail pane saved by a process that ended, one fresh instance per screen (`KarnakNavigator.restoreOverlay`);
  /// nil, logged, when the engine can't.
  func restoreDetail(_ screens: [SavedPaneScreen]) -> (any StackSession)?
}

extension ScreenOpening {
  func openFlow(_ request: FlowRequest) throws -> (any FlowSession)? { nil }
  func isOrphanedFlowEntry(_ entryId: String) -> Bool { false }
  var savedStateScope: String { "" }
  func restoreDetail(_ screens: [SavedPaneScreen]) -> (any StackSession)? { nil }
}

/// An overlay's stack as the views use it: the entries to draw, and the report of a dismissal.
@MainActor
protocol StackSession: AnyObject {
  /// Calls `listener` with the entries, bottom first, now and with every change, on the main
  /// thread, until the returned function is called. The list is empty once the overlay closed.
  func observe(_ listener: @escaping ([StackEntrySession]) -> Void) -> () -> Void
  /// The user dismissed the entry `id` (back, a swipe down): it and the entries above it end.
  func entryRemoved(_ id: String)
}

/// One entry of a contained stack: its id and what it shows, either the screen instance the
/// engine opened for it or a native route a flow runs (drawn by the app).
struct StackEntrySession {
  let id: String
  /// The screen instance of a Karnak entry; nil for a native route.
  let screen: (any ScreenSession)?
  /// The native route the entry shows, with the handle that ends it; nil for a screen.
  let route: KarnakRouteTarget?
  /// The params the entry was opened with, JSON host values: what a saved detail pane reopens it with.
  let params: [String: Any]

  init(id: String, screen: any ScreenSession, params: [String: Any] = [:]) {
    self.id = id
    self.screen = screen
    self.params = params
    route = nil
  }

  init(id: String, route: KarnakRouteTarget) {
    self.id = id
    screen = nil
    self.route = route
    params = route.params
  }
}

/// A `ContainedStack` as a ``StackSession``.
@MainActor
final class ControllerStack: StackSession {
  // Set once by a nonisolated initializer; the engine's types are safe to hold from any thread.
  nonisolated(unsafe) private let stack: ContainedStack
  nonisolated(unsafe) private let session: (ScreenController) -> any ScreenSession

  nonisolated init(
    _ stack: ContainedStack, session: @escaping (ScreenController) -> any ScreenSession
  ) {
    self.stack = stack
    self.session = session
  }

  func observe(_ listener: @escaping ([StackEntrySession]) -> Void) -> () -> Void {
    let session = session
    let subscription = stack.observeEntries { entries in
      MainActor.assumeIsolated {
        listener(entries.map { entry in Self.session(entry, makeSession: session) })
      }
    }
    return { subscription.cancel() }
  }

  func entryRemoved(_ id: String) {
    stack.entryRemoved(entryId: id)
  }

  /// A route entry has no screen to follow (the engine's is inert); its native screen is the app's.
  private nonisolated static func session(
    _ entry: StackEntry, makeSession: (ScreenController) -> any ScreenSession
  ) -> StackEntrySession {
    guard let route = entry.route else {
      return StackEntrySession(
        id: entry.entryId, screen: makeSession(entry.screen), params: entry.params)
    }
    let target = KarnakRouteTarget(
      id: route, params: entry.params,
      handle: entry.handle.map(KarnakFlowHandle.init))
    return StackEntrySession(id: entry.entryId, route: target)
  }
}

/// A `ScreenController` as a ``ScreenSession``.
@MainActor
final class ControllerSession: ScreenSession {
  private let controller: ScreenController

  init(_ controller: ScreenController) {
    self.controller = controller
  }

  var screenId: String? { controller.screenId }

  func observe(_ listener: @escaping (ScreenState) -> Void) -> () -> Void {
    let subscription = ScreenObservationKt.observe(controller, listener: listener)
    return { subscription.cancel() }
  }

  func refresh() {
    controller.refresh()
  }

  func askSignIn() {
    controller.askSignIn()
  }

  var canGoBack: Bool { controller.canGoBack }

  func goBack() {
    controller.goBack()
  }

  func stepBack() {
    controller.stepBack(to: nil)
  }

  func setEnvironment(_ environment: ScreenEnvironment) {
    controller.setEnvironment(environment: environment)
  }

  func click(_ handle: ActionHandle) {
    controller.click(handle: handle)
  }

  func appear(_ handle: ActionHandle) {
    controller.appear(handle: handle)
  }

  func near(_ handle: ActionHandle) {
    controller.near(handle: handle)
  }

  func event(_ handle: ActionHandle, payload: KarnakValue, byUser: Bool, generation: Int64) {
    controller.event(handle: handle, payload: payload, byUser: byUser, generation: generation)
  }

  func setHostActions(_ actions: HostActions) {
    controller.setHostActions(actions: actions)
  }

  func valueChange(_ key: NodeKey, _ value: String?) {
    let typed: KarnakValue = value.map { KarnakValueText.make(value: $0) } ?? KarnakValueNull.shared
    controller.valueChange(key: key, value: typed)
  }

  func checkedChange(_ key: NodeKey, _ checked: Bool) {
    controller.valueChange(key: key, value: KarnakValueBool.make(value: checked))
  }

  func selectionChange(_ key: NodeKey, _ values: [String]) {
    let items: [KarnakValue] = values.map { KarnakValueText.make(value: $0) }
    controller.valueChange(key: key, value: KarnakValueArray.make(values: items))
  }

  func rangeChange(_ key: NodeKey, lower: Double, upper: Double) {
    let items: [KarnakValue] = [
      KarnakValueNumber.make(value: lower), KarnakValueNumber.make(value: upper),
    ]
    controller.valueChange(key: key, value: KarnakValueArray.make(values: items))
  }

  func customValueChange(_ key: NodeKey, _ value: KarnakValue) {
    controller.valueChange(key: key, value: value)
  }

  func focusChange(_ key: NodeKey, _ focused: Bool) {
    controller.focusChange(key: key, focused: focused)
  }

  func imeAction(_ key: NodeKey) {
    controller.imeAction(key: key)
  }

  func pickerOpen(_ key: NodeKey) {
    controller.pickerOpen(key: key)
  }

  func observeEffects(_ listener: @escaping (EffectRequest) -> Void) -> () -> Void {
    let subscription = ScreenObservationKt.observeEffects(controller) { effect in
      if let request = EffectRequest(effect, session: { ControllerSession($0) }) {
        listener(request)
      }
    }
    return { subscription.cancel() }
  }

  func dialogButton(_ effectId: String, _ choice: DialogChoice) {
    controller.dialogButton(effectId: effectId, choice: choice)
  }

  func effectDismissed(_ effectId: String) {
    controller.effectDismissed(effectId: effectId)
  }

  func floatingDismissed(_ key: String, _ reason: FloatingDismissReason) {
    controller.floatingDismissed(key: key, reason: reason)
  }

  func setForeground(_ foreground: Bool) {
    controller.setForeground(foreground: foreground)
  }

  func saveState() -> String? {
    controller.saveState()
  }

  func restoreState(_ saved: String) {
    controller.restoreState(saved: saved)
  }

  func close() {
    controller.close()
  }
}
