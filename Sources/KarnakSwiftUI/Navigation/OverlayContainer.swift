import KarnakCore
import SwiftUI

extension View {
  /// Resolves the screens of `overlay` for the container this view fills: they take the size class of the sheet or the
  /// cover, not of the screen that opened it, and follow the color scheme and the layout direction as they change.
  /// `environment` makes the environment of a container that many points wide.
  func overlayContainer(
    _ overlay: OverlayModel, environment: @escaping (Double) -> ScreenEnvironment
  ) -> some View {
    modifier(OverlayContainer(overlay: overlay, environment: environment))
  }

  /// Resolves the screens of `overlay` for `environment`, that of the container they are drawn in; nil while that isn't
  /// measured. They hear it in the update that brings it, before its frame is drawn.
  func overlayEnvironment(
    _ environment: ScreenEnvironment?, of overlay: OverlayModel
  ) -> some View {
    onChange(
      of: ContainerEnvironment(overlay: ObjectIdentifier(overlay), environment: environment),
      initial: true
    ) {
      if let environment { overlay.setEnvironment(environment) }
    }
  }
}

/// What a container tells an overlay: another overlay in the same container hears it too, also one with the same
/// ``OverlayModel/id``, which is unique only within a screen instance. The view that holds this key holds its overlay
/// too, until it is given the next one, so the two are alive together and never share an identifier.
private struct ContainerEnvironment: Equatable {
  let overlay: ObjectIdentifier
  let environment: ScreenEnvironment?
}

private struct OverlayContainer: ViewModifier {
  let overlay: OverlayModel
  let environment: (Double) -> ScreenEnvironment
  @Environment(\.karnakContainerWidth) private var forcedWidth
  @State private var measuredWidth: Double?

  func body(content: Content) -> some View {
    let opener = environment(0)
    content
      // An overlay opened from this one reads both here, and what is presented doesn't hear the opener's changes.
      .environment(\.colorScheme, opener.colorMode == .dark ? .dark : .light)
      .environment(\.layoutDirection, opener.layoutDirection == .rtl ? .rightToLeft : .leftToRight)
      .onGeometryChange(for: Double.self) {
        Double($0.size.width)
      } action: {
        measuredWidth = $0
      }
      .overlayEnvironment((forcedWidth ?? measuredWidth).map(environment), of: overlay)
  }
}
