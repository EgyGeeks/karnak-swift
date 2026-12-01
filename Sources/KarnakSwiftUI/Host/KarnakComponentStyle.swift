import KarnakCore
import SwiftUI

/// An interaction state a component variant can style (`docs/theme.md`, Component variants), for
/// ``KarnakTheme/component(_:variant:states:)``. The overrides of every state given apply in the order the theme merges
/// them, later winning: hovered, pressed, focused, selected, error, disabled.
public enum KarnakComponentState: Hashable, Sendable, CaseIterable {
  /// A pointer is over it.
  case hovered
  /// It is being pressed.
  case pressed
  /// It has the keyboard or accessibility focus.
  case focused
  /// It is checked or selected: a selected tab or chip, a checked switch.
  case selected
  /// An input with a validation error.
  case error
  /// It can't be used.
  case disabled

  var engine: ComponentState {
    switch self {
    case .hovered: .hovered
    case .pressed: .pressed
    case .focused: .focused
    case .selected: .selected
    case .error: .error
    case .disabled: .disabled
    }
  }
}

/// A component variant of the theme (`docs/theme.md`, Component variants), such as `button`'s `secondary`, with the
/// states asked for merged, as ``KarnakTheme/component(_:variant:states:)`` reads it: what an app's own control draws
/// so it matches the Karnak ones. A field is nil where the variant leaves it out, so the control keeps its own value.
/// Gradients (`paint`) are not in it: the colors are the ones a client without paints draws.
///
/// ```swift
/// let button = theme?.component("button", variant: "secondary")
/// Text("Add to cart")
///   .padding(button?.padding ?? EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
///   .frame(minHeight: button?.minHeight ?? 44)
///   .background(button?.background ?? .white, in: .rect(cornerRadius: button?.radius ?? 8))
/// ```
public struct KarnakComponentStyle: Equatable, Sendable {
  /// The container color.
  public let background: Color?
  /// The text and icon color.
  public let content: Color?
  /// The label's typography token: read it with ``KarnakTheme/textStyle(_:dynamicTypeSize:)`` or apply it with
  /// ``SwiftUI/View/karnakTextStyle(_:)``.
  public let typography: String?
  /// The inner padding in points; leading and trailing follow the layout direction.
  public let padding: EdgeInsets?
  /// The minimum width in points.
  public let minWidth: CGFloat?
  /// The minimum height in points, such as a 48-point touch target.
  public let minHeight: CGFloat?
  /// The corner radius in points; a pill is a large value, such as `9999`.
  public let radius: CGFloat?
  /// The border: 1 point and the theme's `outline` where the variant names a border but leaves those out.
  public let border: KarnakComponentBorder?
  /// The shadow layers of its elevation token, the first drawn lowest.
  public let elevation: [KarnakThemeShadow]?
  /// The opacity, 0 to 1.
  public let alpha: Double?
  /// The size of icons inside it, in points.
  public let iconSize: CGFloat?
  /// A part's fixed width in points, such as a switch thumb's.
  public let width: CGFloat?
  /// A part's fixed height in points, such as a navigation bar's or a text field underline's thickness.
  public let height: CGFloat?
  /// Its named sub-parts (`docs/components.md`, Input variants; `navigation_bar`'s `indicator`, `icon`, `label` and
  /// `badge`), each merged for the same states.
  public let parts: [String: KarnakComponentStyle]

  init(_ style: ThemeComponentStyle) {
    background = style.background.map(resolvedColor)
    content = style.content.map(resolvedColor)
    typography = style.typography
    padding = style.padding.map(edgeInsets)
    minWidth = style.minWidth.map { points(dp: $0.floatValue) }
    minHeight = style.minHeight.map { points(dp: $0.floatValue) }
    radius = style.radius.map { points(dp: $0.floatValue) }
    border = style.border.map(KarnakComponentBorder.init)
    elevation = style.elevation?.map(KarnakThemeShadow.init)
    alpha = style.alpha.map { Double($0.floatValue) }
    iconSize = style.iconSize.map { points(dp: $0.floatValue) }
    width = style.width.map { points(dp: $0.floatValue) }
    height = style.height.map { points(dp: $0.floatValue) }
    parts = style.parts.mapValues(KarnakComponentStyle.init)
  }
}

/// The border of a ``KarnakComponentStyle``.
public struct KarnakComponentBorder: Equatable, Sendable {
  /// The stroke width in points.
  public let width: CGFloat
  /// The stroke color.
  public let color: Color

  init(_ border: KarnakBorder) {
    width = points(dp: border.width)
    color = resolvedColor(border.color)
  }
}
