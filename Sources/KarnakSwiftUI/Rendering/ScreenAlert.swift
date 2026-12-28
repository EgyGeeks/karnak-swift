import KarnakCore
import SwiftUI

/// What a screen says of its form errors (`docs/renderer-contract.md`, The error of a form): each announcement once, by
/// its sequence, and not the one the screen had when it was first drawn. ``reach`` brings its text into view.
@MainActor
final class ScreenAlert {
  let reach = ScreenReach()
  private var instance: ObjectIdentifier?
  private var highest: Int64?
  /// The text being brought into view, so only that move ends here and not one to a focused input.
  private var shown: String?

  /// The tree of the screen `instance` has `announcement` now: says it and shows its text, when it is a new one. A new
  /// or a cleared one ends a move under way.
  func follow(_ announcement: ScreenAnnouncement?, of instance: ObjectIdentifier) {
    if let shown { reach.stop(shown) }
    shown = nil
    let before = self.instance == instance ? highest : nil
    self.instance = instance
    let sequence = announcement?.sequence ?? 0
    highest = max(sequence, before ?? sequence)
    guard let announcement, let before, sequence > before else { return }
    FloatingAnnouncer.post(announcement.text, true)
    if let key = announcement.key?.value {
      shown = key
      reach.show(key)
    }
  }
}

/// Has `alert` follow the announcements of the screen `instance`, whose sequences start over with another instance.
struct FollowsAnnouncement: ViewModifier {
  private struct Mark: Equatable {
    let instance: ObjectIdentifier
    let sequence: Int64?
  }

  let announcement: ScreenAnnouncement?
  let instance: ObjectIdentifier
  let alert: ScreenAlert

  func body(content: Content) -> some View {
    content.onChange(
      of: Mark(instance: instance, sequence: announcement?.sequence), initial: true
    ) {
      alert.follow(announcement, of: instance)
    }
  }
}
