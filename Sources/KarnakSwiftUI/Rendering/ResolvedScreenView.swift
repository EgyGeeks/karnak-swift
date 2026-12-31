import KarnakCore
import SwiftUI

/// Draws one `ResolvedScreen` (`docs/renderer-contract.md`): the renderer alone, which the
/// level-1 `KarnakContent` (#190) and the screen views build on.
///
/// The view fills the space it is offered and the root fills it (`docs/renderer-contract.md`,
/// The root fills the screen): a root container lays its content out in it from the top start
/// corner, with its own alignment, so give the view a bounded size. The screen's layout direction applies to everything
/// inside. When node recovery removed the root, nothing is drawn and no accessibility
/// elements are added: an empty screen is still a successful load.
///
/// A new tree redraws only what changed: node views are `Equatable` on their node, and the
/// engine shares unchanged subtrees between trees.
struct ResolvedScreenView: View {
  /// The tree to draw.
  let screen: ResolvedScreen
  /// Called with a clickable node's or link run's handle when the user activates it. The
  /// handle is only meaningful to the engine instance that resolved ``screen``.
  let onAction: (ActionHandle) -> Void
  /// Called with the handle of a node with `actions.appear` each time at least half of it is
  /// inside the viewport. The engine runs the actions once per node.
  var onAppear: (ActionHandle) -> Void = { _ in }
  /// Called with the `layout.onNear` handle of a node that comes near the viewport (``NearArea``), once per handle
  /// while the node's view lives. The engine ignores a report it already acted on.
  var onNear: (ActionHandle) -> Void = { _ in }
  /// Called with a node's settled event (a carousel's `pageChange`): its handle, the payload, whether a person caused
  /// it, and the generation of the tree it was raised on.
  var onEvent: (ActionHandle, KarnakValue, Bool, Int64) -> Void = { _, _, _, _ in }
  /// Called with each input's edits, toggles, picks, focus changes and keyboard actions (`InputEvent`).
  var onInput: (InputEvent) -> Void = { _ in }
  /// Called when a floating view ends for a reason the renderer decides (its timer, a swipe, a tap outside, its anchor
  /// gone): the view's key and why. Without it the screen draws no floating layer.
  var onFloatingDismiss: ((String, FloatingDismissReason) -> Void)?
  /// The engine's focus requests for this screen's inputs; without one the view keeps its own, which hears none.
  var focus: InputFocus?
  /// The steps of this screen's form that moves opened; without one the view shows none from the top.
  var steps: StepStart?
  /// Receives renderer diagnostics, such as a node type this renderer can't draw.
  var diagnostics: (String) -> Void = RendererDiagnostics.systemLog
  /// Whether the view reads what the window shows of it (``ViewportProbe``), which `actions.appear`
  /// and `layout.onNear` need. On for the screens a host presents in a window; off where there is none to read, such as
  /// the image renderer of the snapshot tests, which can't draw the probe's UIKit view.
  var measuresViewport = false
  /// Whether the view fills the space it is offered (a screen) or takes only the size its
  /// content needs (a section).
  var fillsSpace = true
  /// Whether the screen hoists its `search` into the system's search field (``ScreenSearch``): a screen does, a
  /// section draws it in its place, as it has no navigation bar of its own.
  var hostsSearch = true

  /// Keeps its identity across updates, so node views reading it don't redraw when the host
  /// passes a new closure (Compose's `rememberUpdatedState`).
  @State private var actions = ActionSink()

  /// Keeps its identity across updates, as ``actions`` does, for the inputs.
  @State private var inputs = InputSink()

  /// The focus of a view given none: kept across updates, so the inputs' environment doesn't change identity.
  @State private var ownFocus = InputFocus()

  /// What the window shows of this view: the viewport of its nodes' appearances.
  @State private var viewport: CGRect?

  /// The tooltip a node of this screen shows.
  @State private var tooltips = TooltipState()

  /// The rows of this screen that scroll effects follow, kept across updates.
  @State private var scrollAnchors = ScrollAnchorProgress()

  /// Says the errors of the screen's forms and shows their texts, kept across updates.
  @State private var alert = ScreenAlert()

  /// The space at the end of the screen while a number pad's bar is up; a sheet that measures the screen brings its own.
  @State private var ownKeypadRoom = KeypadRoom()
  @Environment(\.karnakSheetKeypadRoom) private var sheetKeypadRoom

  private func placement(ofRoot root: ResolvedNode) -> ChildPlacement {
    guard NodeRenderers.registration(for: root).isContainer else { return .standalone }
    return fillsSpace ? .root : .sectionRoot
  }

  var body: some View {
    let keypadRoom = sheetKeypadRoom ?? ownKeypadRoom
    actions.handler = onAction
    actions.appearHandler = onAppear
    actions.nearHandler = onNear
    actions.eventHandler = onEvent
    actions.generation = screen.generation
    inputs.handler = onInput
    return ZStack(alignment: .topLeading) {
      if let root = screen.root.flatMap(drawnNode) {
        NodeView(node: root, placement: placement(ofRoot: root)).equatable()
      }
    }
    .frame(
      maxWidth: fillsSpace ? .infinity : nil, maxHeight: fillsSpace ? .infinity : nil,
      alignment: .topLeading
    )
    .modifier(KeypadRoomSpace(room: keypadRoom, isEnabled: measuresViewport))
    // `.searchable` on the screen's own content, never on the host's stack (ADR 0043, D5).
    .modifier(ScreenSearch(search: hostsSearch ? ScreenSearch.find(in: screen) : nil))
    .background {
      if measuresViewport { ViewportProbe { viewport = $0 } }
    }
    // Inside the environment below, so a floating view reads the same actions, inputs and direction as the content.
    .floatingLayer(screen.floating, dismiss: onFloatingDismiss)
    // Over the floating layer, so a floating view's node shows its tooltip above it too.
    .tooltipLayer()
    .modifier(
      FollowsAnnouncement(
        announcement: screen.announcement, instance: ObjectIdentifier(focus ?? ownFocus),
        alert: alert)
    )
    .modifier(
      FollowsSearchResults(
        found: screen.searchResults, instance: ObjectIdentifier(focus ?? ownFocus))
    )
    .modifier(FocusReach(focus: focus ?? ownFocus, reach: alert.reach))
    .background(alignment: .top) {
      if let steps, screen.steps != nil {
        StepStartView(start: steps, screen: screen, reach: alert.reach)
      }
    }
    .environment(\.karnakStepStart, screen.steps == nil ? nil : steps)
    .environment(\.karnakReach, alert.reach)
    .environment(\.karnakTooltips, tooltips)
    .environment(\.karnakScrollAnchors, scrollAnchors)
    .environment(\.karnakActions, actions)
    .environment(\.karnakInputs, inputs)
    .environment(\.karnakInputFocus, focus ?? ownFocus)
    .environment(\.karnakKeypadRoom, keypadRoom)
    // The sheet's room is this screen's alone, not a section's that the app draws inside it.
    .environment(\.karnakSheetKeypadRoom, nil)
    .environment(\.karnakViewport, viewport)
    .environment(\.karnakScreenViewport, viewport)
    .environment(\.layoutDirection, layoutDirection(screen.layoutDirection))
    .environment(\.karnakScreenLocale, screenLocale(screen.locale))
    .task(id: ObjectIdentifier(screen)) {
      RendererDiagnostics.reportUnsupported(in: screen, to: diagnostics)
    }
  }
}
