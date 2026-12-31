import KarnakCore
import SwiftUI

/// What a screen says of the results of its lists' searches (`docs/renderer-contract.md`, The results of a search):
/// each once, by its sequence, politely, and not the one the screen had when it was first drawn.
@MainActor
final class SearchResults {
  private var instance: ObjectIdentifier?
  private var highest: Int64?

  /// The tree of the screen `instance` has `found` now: says it, when it is new.
  func follow(_ found: SearchAnnouncement?, of instance: ObjectIdentifier) {
    let before = self.instance == instance ? highest : nil
    self.instance = instance
    let sequence = found?.sequence ?? 0
    highest = max(sequence, before ?? sequence)
    guard let found, let before, sequence > before else { return }
    FloatingAnnouncer.post(found.text, false)
  }
}

/// Says each new `found` of the screen `instance`, whose sequences start over with another instance.
struct FollowsSearchResults: ViewModifier {
  private struct Mark: Equatable {
    let instance: ObjectIdentifier
    let sequence: Int64?
  }

  let found: SearchAnnouncement?
  let instance: ObjectIdentifier
  /// Kept across updates.
  @State private var results = SearchResults()

  func body(content: Content) -> some View {
    content.onChange(of: Mark(instance: instance, sequence: found?.sequence), initial: true) {
      results.follow(found, of: instance)
    }
  }
}
