import KarnakCore

/// How a renderer that draws its own chrome (the toast) looks, from the engine's `EffectStyle`. The system alert keeps
/// the system look; a sheet is painted in the style's surface (``OverlayRequest/surface``).
struct EffectAppearance {
  /// The container's background, as the engine's ARGB.
  let surface: Int32
  /// Text on the container, as the engine's ARGB.
  let onSurface: Int32
  /// The theme's body font; nil draws the system body font (tests).
  let body: ResolvedFont?
}

/// A toast the engine asked for: a transient message.
struct ToastRequest {
  let id: String
  /// The tree generation the toast was computed against.
  let generation: Int64
  let message: String
  /// How long it shows.
  let milliseconds: Int64
  let appearance: EffectAppearance
}

/// A dialog the engine asked for. Its buttons' actions stay in the engine.
struct DialogRequest {
  let id: String
  let generation: Int64
  /// The heading; nil for none.
  let title: String?
  let message: String
  let confirm: String
  /// The declining button's label; nil for a dialog with one button.
  let dismiss: String?
}

/// An overlay the engine asked for (`open_screen` with `presentation` `modal`, `sheet` or
/// `detail`): a stack the engine owns and the renderer draws with a `NavigationStack` of its own.
struct OverlayRequest {
  let id: String
  let generation: Int64
  /// `sheet` for a bottom sheet, `modal` for a full-screen cover, `detail` for a detail pane.
  let presentation: KarnakPresentation
  let stack: any StackSession
  /// Whether the renderer ends the stack when the overlay goes: a stack the engine scoped to no screen, as a restored
  /// detail pane's is (`KarnakNavigator.restoreOverlay`). The engine closes every other one with its screen.
  var endedByRenderer = false
  /// The background of a `sheet`, the theme's surface as the engine's ARGB (`EffectStyle.surface`), under the home
  /// indicator too; nil keeps the system's sheet background.
  var surface: Int32?
  /// Whether neither a swipe down nor a tap outside closes a `sheet` (an empty `open_screen.dismissOn`). SwiftUI has
  /// one switch for the two, so a list with one of them leaves both on.
  var staysOpen = false
}

/// The engine asked to move focus to the input `key` (`FocusRequest`).
struct FocusRequestValue {
  let id: String
  let generation: Int64
  /// The input's node key.
  let key: String
}

/// The engine asked to close the on-screen keyboard (`HideKeyboard`, the action `hide_keyboard`).
struct HideKeyboardValue {
  let id: String
  let generation: Int64
}

/// A move opened another step of a form (`StepOpened`): the screen shows from its top and focus goes to the step.
struct StepOpenedValue {
  let id: String
  let generation: Int64
  /// The step's title; nil for none.
  let title: String?
  /// The key of the step's first heading a screen reader can reach; nil for none.
  let heading: String?
}

/// What the engine's effects stream delivers, as the views use it, so tests drive the views
/// with plain values (the engine builds its own effects, and Swift can't).
enum EffectRequest {
  case toast(ToastRequest)
  case dialog(DialogRequest)
  case overlay(OverlayRequest)
  case focus(FocusRequestValue)
  case hideKeyboard(HideKeyboardValue)
  case step(StepOpenedValue)
  /// Close the effect with this id if it is still shown.
  case dismiss(id: String)
}

extension EffectRequest {
  /// Maps the engine's effect; nil for one this renderer doesn't know.
  init?(_ effect: Effect, session makeSession: @escaping (ScreenController) -> any ScreenSession) {
    switch effect {
    case let toast as Toast:
      self = .toast(
        ToastRequest(
          id: toast.id, generation: toast.generation, message: toast.message,
          milliseconds: toast.duration.millis,
          appearance: EffectAppearance(
            surface: toast.style.surface.value, onSurface: toast.style.onSurface.value,
            body: toast.style.body)))
    case let dialog as Dialog:
      self = .dialog(
        DialogRequest(
          id: dialog.id, generation: dialog.generation, title: dialog.title,
          message: dialog.message, confirm: dialog.confirm.label, dismiss: dialog.dismiss?.label))
    case let overlay as Overlay:
      self = .overlay(
        OverlayRequest(
          id: overlay.id, generation: overlay.generation,
          presentation: KarnakPresentation(overlay.stack.presentation),
          stack: ControllerStack(overlay.stack, session: makeSession),
          surface: overlay.style.surface.value, staysOpen: overlay.stack.dismissOn.isEmpty))
    case let focus as FocusRequest:
      self = .focus(
        FocusRequestValue(id: focus.id, generation: focus.generation, key: focus.key.value))
    case let hide as HideKeyboard:
      self = .hideKeyboard(HideKeyboardValue(id: hide.id, generation: hide.generation))
    case let step as StepOpened:
      self = .step(
        StepOpenedValue(
          id: step.id, generation: step.generation, title: step.title, heading: step.heading?.value)
      )
    case let dismiss as Dismiss:
      self = .dismiss(id: dismiss.id)
    default:
      return nil
    }
  }
}
