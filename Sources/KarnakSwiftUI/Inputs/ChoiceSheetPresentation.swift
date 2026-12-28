import SwiftUI
import UIKit

extension View {
  /// Presents the sheet of a choice field in the direction and the color mode of the screen this view is in
  /// (`docs/renderer-contract.md`, Choice sheet). With `full`, a window under 600 points wide gets it as a full screen.
  func choiceSheet<Sheet: View>(
    isPresented: Binding<Bool>, full: Bool, onDismiss: @escaping () -> Void,
    @ViewBuilder content: @escaping () -> Sheet
  ) -> some View {
    modifier(
      ChoiceSheetPresentation(
        isPresented: isPresented, full: full, onDismiss: onDismiss, sheet: content))
  }
}

private struct ChoiceSheetPresentation<Sheet: View>: ViewModifier {
  @Binding var isPresented: Bool
  let full: Bool
  let onDismiss: () -> Void
  @ViewBuilder let sheet: () -> Sheet
  // Read here, not in the sheet: what is presented takes both from the phone, not from the screen that opened it.
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.layoutDirection) private var layoutDirection
  /// Reads the window the field is in: the app may have several, of different sizes.
  @State private var window = WindowHolder()
  /// What the open sheet was presented as: a window resized while it is open does not present it anew.
  @State private var opened: Bool?

  func body(content: Content) -> some View {
    let size = window.size
    let covers = opened ?? (full && (size?.width ?? .infinity) < mediumWindowWidth)
    content
      .background(WindowProbe(holder: window).accessibilityHidden(true))
      .sheet(isPresented: presented(!covers), onDismiss: closed) {
        drawn(covers: false, windowHeight: size?.height)
      }
      .fullScreenCover(isPresented: presented(covers), onDismiss: closed) {
        // A cover takes no VoiceOver escape of its own, as a sheet does.
        drawn(covers: true, windowHeight: size?.height).accessibilityAction(.escape) {
          isPresented = false
        }
      }
  }

  private func presented(_ this: Bool) -> Binding<Bool> {
    Binding(get: { this && isPresented }, set: { if this { isPresented = $0 } })
  }

  private func drawn(covers: Bool, windowHeight: CGFloat?) -> some View {
    sheet()
      .environment(\.karnakChoiceSheetWindowHeight, windowHeight)
      .environment(\.karnakChoiceSheetCovers, covers)
      .environment(\.colorScheme, colorScheme)
      .environment(\.layoutDirection, layoutDirection)
      // The environment reaches the content only; this sets the sheet itself and the ground the system draws.
      .preferredColorScheme(colorScheme)
      .onAppear { opened = covers }
  }

  private func closed() {
    opened = nil
    onDismiss()
  }
}

/// From this width a window is of the `medium` class (`docs/protocol.md`, Client obligations), and a sheet never covers
/// it.
private let mediumWindowWidth: CGFloat = 600

/// The window a view is in, by way of a UIKit view beside it.
@MainActor
private final class WindowHolder {
  weak var view: UIView?

  var size: CGSize? { view?.window?.bounds.size }
}

private struct WindowProbe: UIViewRepresentable {
  let holder: WindowHolder

  func makeUIView(context: Context) -> UIView {
    let view = UIView()
    view.isUserInteractionEnabled = false
    view.isAccessibilityElement = false
    holder.view = view
    return view
  }

  func updateUIView(_ view: UIView, context: Context) {
    holder.view = view
  }
}
