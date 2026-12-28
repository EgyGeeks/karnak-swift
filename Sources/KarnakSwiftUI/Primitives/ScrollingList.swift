import KarnakCore
import SwiftUI

/// The lazy list: a vertical `ScrollView` of a `LazyVStack` whose rows are built by key, so a row keeps its
/// state and the scroll keeps its place when an update keeps the keys (``ListAnchoring``). A row sits in the
/// list's width at its own `align`; one that `stretch`es or `fill`s takes all of it. Each row sees the list's
/// own viewport for `actions.appear`, and the content padding scrolls with the rows. A list with a pinned row or tabs
/// whose panels flow draws its rows in sections (``ListSectionsView``, ADR 0055); any other keeps the plain stack. A
/// row scroll effects follow reports its progress (``ScrollAnchorReport``).
struct ScrollingList: View {
  let list: ResolvedList
  let placement: ChildPlacement

  @Environment(\.karnakViewport) private var outerViewport
  @State private var viewport: CGRect?
  @State private var contentHeight: CGFloat = .infinity
  @State private var anchoring = ListAnchoring()
  @State private var scrollReporter = ListScrollReporter()
  @State private var choices = TabChoices()
  @State private var flowing = FlowingFrames()
  @State private var anchorPlaces = ListAnchorPlaces()
  @State private var reach = ListReach()
  @Environment(\.karnakScrollAnchors) private var scrollAnchors
  @Environment(\.karnakActions) private var actions
  @Environment(\.karnakComponents) private var components

  /// Points the reporter at this list's trigger, and at the finger that moves it (a programmatic move is no person's).
  private func configure(_ reporter: ListScrollReporter, handle: ActionHandle?) {
    reporter.isGestureActive = { [anchoring] in anchoring.anchors.scroll?.isGestureActive ?? false }
    reporter.send = { [actions] payload, byUser in
      if let handle { actions.event(handle, payload: payload, byUser: byUser) }
    }
  }

  /// Tells the reach which rows the list has now; it asks for them only to show a node.
  private func configure(_ reach: ListReach, sections: [ListSection]?) {
    reach.entries = { [list, components] in
      sections?.flatMap(\.entries)
        ?? list.children.compactMap { components.drawnNode($0).map(ListEntry.row) }
    }
    reach.anchors = anchoring.anchors
    reach.isGestureActive = { [anchoring] in anchoring.anchors.scroll?.isGestureActive ?? false }
  }

  /// A list that hugs its height (`wrap` with a `maxHeight`) is as tall as its rows up to the maximum.
  private var hugsContent: Bool { placement.wraps(.vertical, of: list.layout) }

  var body: some View {
    let measures = outerViewport != nil
    // In `body`, not `onChange`: the row at the top must be captured before the new rows are laid out, as the
    // screen's `ContentGate` captures it before an update, and `onChange` runs after that layout.
    let sections =
      ListSection.needed(by: list) ? ListSection.of(list, components: components) : nil
    anchoring.rowsChanged(to: sections?.flatMap(\.keys) ?? list.children.map(\.key.value))
    let scrollHandle = list.events[scrollChangeEvent]
    let reportsScroll = scrollHandle != nil
    configure(scrollReporter, handle: scrollHandle)
    configure(reach, sections: sections)
    anchorPlaces.anchors = scrollAnchors
    let followed = list.children.contains { $0.layout.scrollAnchor != nil }
    return ScrollView {
      LazyVStack(
        alignment: .leading, spacing: points(dp: list.spacing),
        pinnedViews: sections == nil ? [] : .sectionHeaders
      ) {
        if let sections {
          ListSectionsView(
            sections: sections, inset: points(dp: list.pinInset), spacing: points(dp: list.spacing),
            choices: choices, frames: flowing)
        } else {
          ForEach(list.children.compactMap { components.drawnNode($0) }, id: \.key.value) { child in
            ListRow(node: child)
              .modifier(RowAnchorModifier(key: child.key.value))
              .scrollAnchor(child.layout.scrollAnchor)
          }
        }
      }
      .anchorPlaces(followed ? anchorPlaces : nil)
      .padding(edgeInsets(list.contentPadding))
      .scrollSentinel(isEnabled: reportsScroll) { scrollReporter.moved(to: $0) }
      .onGeometryChange(for: CGFloat.self) {
        $0.size.height
      } action: {
        contentHeight = $0
      }
      .background {
        if measures {
          ScrollProbe { anchoring.attach($0) }
          ViewportProbe { viewport = $0 }
        }
        if sections != nil { ScrollProbe { [flowing] in flowing.scroll = $0 } }
      }
    }
    .measuresScroll()
    .reportsScrollOffset(isEnabled: reportsScroll) { scrollReporter.moved(to: $0) }
    // The room a floating view reserves at the end of the screen's list, for the first list only (ADR 0038, D19).
    .floatingReserved()
    .frame(maxHeight: hugsContent ? contentHeight : .infinity)
    .modifier(ReachableRows(list: reach))
    .environment(\.karnakViewport, measures ? viewport : nil)
    .environment(\.karnakRowAnchors, anchoring.anchors)
  }
}

/// One row of a lazy list: its node in a slot as wide as the list, placed by the row's own `align`.
struct ListRow: View {
  let node: ResolvedNode

  var body: some View {
    let align = node.layout.align
    let stretches = align.map { $0 == .stretch } ?? false
    NodeView(
      node: node,
      placement: ChildPlacement(acceptsProposal: stretches ? [.horizontal] : [])
    )
    .equatable()
    .modifier(FrameReport(key: node.key.value))
    .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment(align), vertical: .top))
    .modifier(LazyRowFloor())
  }

  private func alignment(_ align: KarnakSelfAlignment?) -> HorizontalAlignment {
    switch align {
    case .center: .center
    case .end: .trailing
    default: .leading
    }
  }
}

/// Keeps a lazy row's slot from being exactly 0 points tall, so a list whose first rows draw nothing (a custom node's
/// 0-height fallback, a host renderer that draws 0 pt) still draws the rest (#3955).
///
/// A `LazyVStack` whose first two rows are exactly 0 pt tall lays out none of its rows: its content is only its padding,
/// whatever follows (`LazyRowFloorTests` holds this case). In manual experiments on iOS 27.2, one such row, two further
/// down, or rows a hair taller (1e-9 pt) drew normally. Apple documents that a lazy stack sizes the rows it hasn't
/// placed from "the average size of views that have been placed before" (WWDC26, Dive into lazy stacks and scrolling
/// with SwiftUI: https://developer.apple.com/videos/play/wwdc2026/321/); the collapse at exactly zero is not
/// documented, only shown by experiment. So the slot has a floor far below a pixel: the node inside keeps its own 0-height frame at
/// the slot's top, and the rows below move by a millionth of a point per empty row, which no screen can show. The
/// list's spacing is unchanged.
struct LazyRowFloor: ViewModifier {
  /// The floor, in points.
  static let height: CGFloat = 1e-6

  func body(content: Content) -> some View {
    content.frame(minHeight: Self.height, alignment: .top)
  }
}
