import SwiftUI

extension EnvironmentValues {
  /// Whether what moves by itself below stands still because its screen is not shown: countdowns don't tick or raise
  /// `elapsed`, and loops stop (`docs/renderer-contract.md`, Countdown, Loop effects and Canvas). True under a detail
  /// pane drawn over the screen, in a pane's entry below the top one, and while the screen is out of the window (a push
  /// above it, another tab).
  ///
  /// Not ``karnakCovered``, which holds the reports `appear` and `near`: a screen its detail pane covers stands still
  /// but still sends those.
  @Entry var karnakStandsStill = false
}

extension View {
  /// Makes what moves by itself in this view stand still while `still`, and whenever the view around it does.
  func standsStill(_ still: Bool) -> some View {
    transformEnvironment(\.karnakStandsStill) { $0 = $0 || still }
  }

  /// Makes what moves by itself in this view stand still while the view is out of the window. Apply it to a view that
  /// stays the same from phase to phase: one replaced while it is hidden would not know that it is.
  func standsStillWhileHidden() -> some View {
    modifier(StandsStillWhileHidden())
  }

  /// Starts over for what a screen presents above everything (a sheet, a cover): it is shown, also when the screen it
  /// inherits the environment of is covered.
  func shownAboveItsScreen() -> some View {
    environment(\.karnakStandsStill, false).environment(\.karnakCovered, false)
  }
}

private struct StandsStillWhileHidden: ViewModifier {
  @State private var hidden = false

  func body(content: Content) -> some View {
    content
      .standsStill(hidden)
      .onAppear { hidden = false }
      .onDisappear { hidden = true }
  }
}
