import KarnakCore
import SwiftUI
import UIKit

/// The project's theme for the app's own views (`docs/integration.md`, Match your native screens to the theme): its
/// colors, typography, spacing, radii and elevation by the project's token names, in the environment's color scheme,
/// so a native view matches the Karnak screens beside it. Read it with `@Environment(\.karnakTheme)` below
/// `.karnakHost`:
///
/// ```swift
/// @Environment(\.karnakTheme) private var theme
///
/// var body: some View {
///   Text("Total")
///     .karnakTextStyle("h1")
///     .foregroundStyle(theme?.color("commerce") ?? .accentColor)
/// }
/// ```
///
/// Every lookup is `nil` for a name the theme lacks, so the app falls back to its own value; a lookup does no I/O.
/// Two are equal when they are the same theme revision in the same scheme and Dynamic Type size with the same theme
/// faces registered, so a view that reads it draws again when the user's text size changes or a face its text style
/// uses lands.
public struct KarnakTheme: Equatable, @unchecked Sendable {
  // The engine's theme is immutable and safe to share between threads; the registry is read on the main actor only.
  private let theme: ScreenTheme
  private let fonts: ThemeFontRegistry?
  /// The registry's count of registered faces when this value was made (``ThemeFontRegistry/registered``).
  private let fontsRegistered: Int
  /// The environment's Dynamic Type size where this value was read: what ``textStyle(_:dynamicTypeSize:)`` scales to.
  private let dynamicTypeSize: DynamicTypeSize

  /// The theme revision (`docs/theme.md`), the same on every device given that release.
  public var revision: String { theme.revision }
  /// Whether the colors are the dark mode's: the environment's `colorScheme`.
  public let isDark: Bool

  init(
    _ theme: ScreenTheme, isDark: Bool, dynamicTypeSize: DynamicTypeSize = .large,
    fonts: ThemeFontRegistry? = nil, fontsRegistered: Int = 0
  ) {
    self.theme = theme
    self.isDark = isDark
    self.dynamicTypeSize = dynamicTypeSize
    self.fonts = fonts
    self.fontsRegistered = fontsRegistered
  }

  private var mode: ColorMode { isDark ? .dark : .light }

  /// The color `name`: a semantic color (`surface`, `onSurface`), a palette color or a `#RRGGBB` / `#AARRGGBB` hex,
  /// in the order a node resolves a color in. A required semantic color the theme lacks is the SDK's baseline's.
  public func color(_ name: String) -> Color? {
    theme.color(name: name, mode: mode).map(resolvedColor)
  }

  /// The spacing token `name` in points (`docs/theme.md`, Spacing and radii).
  public func spacing(_ name: String) -> CGFloat? {
    theme.spacing(name: name).map { points(dp: $0.floatValue) }
  }

  /// The radius token `name` in points (`docs/theme.md`, Spacing and radii); a pill is a large value, such as `9999`.
  public func radius(_ name: String) -> CGFloat? {
    theme.radius(name: name).map { points(dp: $0.floatValue) }
  }

  /// The shadow layers of elevation token `name` (`docs/theme.md`, Elevation), the first drawn lowest; a layer whose
  /// color the theme lacks takes its `shadow` color.
  public func elevation(_ name: String) -> [KarnakThemeShadow]? {
    theme.elevation(name: name, mode: mode)?.map(KarnakThemeShadow.init)
  }

  /// The typography token `name` as a screen draws it, scaled by Dynamic Type as Karnak text is: at the environment's
  /// size where the theme was read, or at `dynamicTypeSize` when given. It has the theme's face once it is
  /// registered, and the system font at the same size and weight until then. Prefer
  /// ``SwiftUI/View/karnakTextStyle(_:)``, which applies it and draws again when the face lands. `body` is required,
  /// so a theme without it has the baseline's.
  @MainActor
  public func textStyle(
    _ name: String, dynamicTypeSize: DynamicTypeSize? = nil
  ) -> KarnakTextStyle? {
    guard let style = theme.textStyle(name: name) else { return nil }
    let traits = UITraitCollection(
      preferredContentSizeCategory: UIContentSizeCategory(dynamicTypeSize ?? self.dynamicTypeSize))
    return KarnakTextStyle(style, traits: traits, postScriptName: fonts?.postScriptName(for:))
  }

  /// The component `type`'s `variant` (`docs/theme.md`, Component variants), such as `button`'s `secondary` or
  /// `navigation_bar`'s `default`, with the overrides of `states` merged as for a node in those states, its colors in
  /// this scheme: what the app's own control draws to match the Karnak ones. Nil when the theme lacks the variant,
  /// except `default`, which falls back to the SDK's as a node's does; a type with no variants at all is nil. Lengths a
  /// theme keys by size class take their base (compact) value.
  public func component(
    _ type: String, variant: String = "default", states: Set<KarnakComponentState> = []
  ) -> KarnakComponentStyle? {
    theme.component(
      type: type, mode: mode, variant: variant, states: Set(states.map(\.engine))
    ).map(KarnakComponentStyle.init)
  }

  public static func == (lhs: KarnakTheme, rhs: KarnakTheme) -> Bool {
    lhs.theme.revision == rhs.theme.revision && lhs.isDark == rhs.isDark
      && lhs.dynamicTypeSize == rhs.dynamicTypeSize && lhs.fonts === rhs.fonts
      && lhs.fontsRegistered == rhs.fontsRegistered
  }
}

/// A typography token of ``KarnakTheme`` resolved at one Dynamic Type size, as a Karnak `text` node starts from it.
public struct KarnakTextStyle: Equatable, Sendable {
  /// The font: the theme's face when it is registered, else the system font at the same size and weight.
  public let font: Font
  /// The font size in points, scaled for Dynamic Type.
  public let size: CGFloat
  /// The height of one line in points, scaled for Dynamic Type; nil for the font's own.
  public let lineHeight: CGFloat?
  /// The letter spacing in points (`tracking`).
  public let tracking: CGFloat
  /// The PostScript name the theme's face is registered under, or nil while it loads, without one, or if it can't be
  /// used: the name a `UIFont(name:size:)` or an attributed string takes.
  public let postScriptName: String?
  /// The space SwiftUI's `lineSpacing` takes so each line is ``lineHeight`` tall; 0 without one.
  let lineSpacing: CGFloat
  /// What ``uiFont`` is made of: the token's weight, italic and digits, and the face's own weight and italic.
  private let uiFontTraits: UIFontTraits

  /// The same font for UIKit, for chrome UIKit draws, such as a navigation bar's titles
  /// (`UINavigationBarAppearance.titleTextAttributes`): the theme's face once registered, at ``size``, else the system
  /// font at the same size and weight. A UIKit bar doesn't redraw by itself: set its appearance again when
  /// `\.karnakTheme` changes (a face lands or the text size changes).
  public var uiFont: UIFont {
    resolvedUIFont(uiFontTraits, points: size, postScriptName: postScriptName)
  }

  init(
    _ style: ThemeTextStyle, traits: UITraitCollection,
    postScriptName faceName: ((ResolvedFontFace) -> String?)?
  ) {
    let font = style.font
    let name = font.face.flatMap { faceName?($0) }
    let points = textPoints(sp: font.size, traits: traits)
    self.font = resolvedFont(font, scaledPoints: points, postScriptName: name)
    self.postScriptName = name
    uiFontTraits = UIFontTraits(font)
    size = points
    tracking = KarnakSwiftUI.tracking(em: font.letterSpacing, fontPoints: points)
    let lineHeight = style.lineHeight.map { textPoints(sp: $0.floatValue, traits: traits) }
    self.lineHeight = lineHeight
    lineSpacing = lineHeight.map { max(0, $0 - naturalLineHeight(name, points)) } ?? 0
  }
}

/// One shadow layer of a theme's elevation token (``KarnakTheme/elevation(_:)``), as CSS's `box-shadow` reads one.
public struct KarnakThemeShadow: Equatable, Sendable {
  /// How far the shadow is moved from the shape, in points; `y` grows downward.
  public let x: CGFloat
  /// See ``x``.
  public let y: CGFloat
  /// The blur radius in points.
  public let blur: CGFloat
  /// How much the shadow grows (or, negative, shrinks) before it is blurred, in points.
  public let spread: CGFloat
  /// The shadow's color, with its alpha.
  public let color: Color

  init(_ shadow: KarnakShadow) {
    x = points(dp: shadow.x)
    y = points(dp: shadow.y)
    blur = points(dp: shadow.blur)
    spread = points(dp: shadow.spread)
    color = resolvedColor(shadow.color)
  }
}

extension EnvironmentValues {
  /// The project's theme in this environment's color scheme (``KarnakTheme``), below `.karnakHost`; nil outside one,
  /// while the theme loads, and while the device holds no project theme (a fresh install offline, with no bundled
  /// snapshot), when the app uses its own values: `\.karnakThemeState` tells loading from none. A theme the client
  /// holds already (after `loadTheme()` or a screen) is there from the first frame; on a cold launch it is nil for a
  /// moment, then the theme cached on the device. The first read loads the theme off the main thread as a first screen
  /// would, which fixes it for the session: a theme released later applies from the next launch. Views that read it
  /// draw again when the client holds another theme or the color scheme changes. It is read-only: the app can't put a
  /// screen on another theme.
  public var karnakTheme: KarnakTheme? {
    karnakThemeHostState.read(isDark: colorScheme == .dark, dynamicTypeSize: dynamicTypeSize)
  }
}

/// Where the project's theme is for the app's own views (`\.karnakThemeState`): still loading, held, or not on this
/// device. An app that must not draw its own tokens first and restyle a moment later shows its splash or placeholder
/// while it is ``loading``:
///
/// ```swift
/// @Environment(\.karnakThemeState) private var themeState
///
/// var body: some View {
///   switch themeState {
///   case .loading: SplashView()
///   case .none: HomeView(tokens: .app)
///   case .ready(let theme): HomeView(tokens: .init(theme))
///   }
/// }
/// ```
public enum KarnakThemeState: Equatable, Sendable {
  /// The host's first load of the theme hasn't ended, and no theme is held yet.
  case loading
  /// The load ended and the device holds no project theme (a fresh install offline, with no bundled snapshot), or
  /// there is no `.karnakHost` above: the app uses its own values. A screen's load can still bring the first theme
  /// later in the process, which moves this to ``ready(_:)``.
  case none
  /// The device holds the project's theme, as `\.karnakTheme` reads it.
  case ready(KarnakTheme)
}

extension EnvironmentValues {
  /// Where the project's theme is (``KarnakThemeState``), below `.karnakHost`: ``KarnakThemeState/ready(_:)`` from the
  /// first frame when the client holds the theme already (after `loadTheme()` or a screen),
  /// ``KarnakThemeState/loading`` while the host's first load runs (on a cold launch, for a moment, then
  /// ``KarnakThemeState/ready(_:)`` from the theme cached on the device), and ``KarnakThemeState/none`` once it ended
  /// with no theme, and outside a host. Reading it starts the load as `\.karnakTheme` does.
  public var karnakThemeState: KarnakThemeState {
    karnakThemeHostState.state(isDark: colorScheme == .dark, dynamicTypeSize: dynamicTypeSize)
  }
}

extension View {
  /// Applies the theme's typography token `name` as a Karnak `text` node does: its font (the theme's face once
  /// registered), tracking and line height, at the environment's Dynamic Type size. Without a theme, or for a name
  /// the theme lacks, it changes nothing, so the view keeps the app's own style.
  public func karnakTextStyle(_ name: String) -> some View {
    modifier(KarnakTextStyleModifier(name: name))
  }
}

private struct KarnakTextStyleModifier: ViewModifier {
  let name: String
  @Environment(\.karnakTheme) private var theme

  func body(content: Content) -> some View {
    if let style = theme?.textStyle(name) {
      content
        .font(style.font)
        .tracking(style.tracking)
        .lineSpacing(style.lineSpacing)
        .padding(.vertical, style.lineSpacing / 2)
    } else {
      content
    }
  }
}
