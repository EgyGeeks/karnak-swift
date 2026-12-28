import KarnakCore
import SwiftUI
import UIKit

/// The parts the sheet of a `select` (``SelectSheet``) and that of a `checkbox_group` (``GroupSheet``) share: the title,
/// the search field, the list with what it says when it lists nothing, and the options error under it
/// (`docs/renderer-contract.md`, Choice sheet).
struct ChoiceSheetShell<Content: View>: View {
  /// The sheet's title, which is also its search field's accessible name: the hint in the field changes with the
  /// options.
  let title: String
  let searchHint: String?
  @Binding var query: String
  /// The button at the end of the title's row and what it does; `nil` for none.
  var done: (text: String, action: () -> Void)?
  /// The button at the start of the title's row, for a full screen that has no Done; `nil` for none.
  var close: (text: String, action: () -> Void)?
  /// How often `clear_search` ran (#5176). Each change empties the search field and puts the focus in it.
  var searchClears: Int64 = 0
  /// The least height of the sheet, from its `menu` part; `nil` for none.
  var minHeight: CGFloat?
  @ViewBuilder let content: () -> Content
  @Environment(\.karnakChoiceSheetWindowHeight) private var windowHeight

  var body: some View {
    NavigationStack {
      content()
        .background(
          SearchFieldReach(name: title, clears: searchClears).accessibilityHidden(true)
        )
        .onChange(of: searchClears) { _, _ in query = "" }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(
          text: $query, placement: .navigationBarDrawer(displayMode: .always),
          prompt: searchHint.map { Text(verbatim: $0) }
        )
        .modifier(TitleRowStays())
        .toolbar {
          if let close {
            ToolbarItem(placement: .cancellationAction) {
              Button(close.text, action: close.action)
            }
          }
          if let done {
            ToolbarItem(placement: .confirmationAction) {
              Button(done.text, action: done.action)
            }
          }
        }
    }
    .presentationDetents(sheetDetents(minHeight: minHeight, window: windowHeight))
  }
}

extension EnvironmentValues {
  /// Whether the choice sheet this view is in covers the whole screen (`sheetSize: "full"` on a narrow window).
  @Entry var karnakChoiceSheetCovers = false
  /// The height of the window the choice field is in.
  @Entry var karnakChoiceSheetWindowHeight: CGFloat?
}

/// Medium and large; a sheet that may not be as short as medium, half the window, opens at its least height instead.
func sheetDetents(minHeight: CGFloat?, window: CGFloat?) -> Set<PresentationDetent> {
  guard let minHeight, let window, minHeight > window / 2 else { return [.medium, .large] }
  return [.height(minHeight), .large]
}

/// Keeps the title's row, with its button, while the search field has the focus.
private struct TitleRowStays: ViewModifier {
  func body(content: Content) -> some View {
    if #available(iOS 17.1, *) {
      content.searchPresentationToolbarBehavior(.avoidHidingContent)
    } else {
      content
    }
  }
}

/// Reaches the system's search field, which SwiftUI names by its prompt and can't name otherwise, nor focus before
/// iOS 18.
private struct SearchFieldReach: UIViewControllerRepresentable {
  let name: String
  let clears: Int64

  func makeUIViewController(context: Context) -> Reach { Reach() }

  func updateUIViewController(_ controller: Reach, context: Context) {
    controller.name = name
    // The count the sheet opens with is not a clearing: opening raises no keyboard.
    let again = controller.clears.map { $0 != clears } ?? false
    controller.clears = clears
    // After SwiftUI has set the search controller up, or its prompt anew.
    DispatchQueue.main.async { [weak controller] in
      controller?.apply()
      if again { controller?.focus() }
    }
  }

  final class Reach: UIViewController {
    var name = ""
    var clears: Int64?

    override func loadView() {
      view = UIView()
      view.isUserInteractionEnabled = false
      view.isAccessibilityElement = false
    }

    override func viewDidAppear(_ animated: Bool) {
      super.viewDidAppear(animated)
      apply()
    }

    override func viewDidLayoutSubviews() {
      super.viewDidLayoutSubviews()
      apply()
    }

    func apply() {
      field?.accessibilityLabel = name
    }

    /// Puts the keyboard's focus and VoiceOver's in the field.
    func focus() {
      guard let field else { return }
      field.becomeFirstResponder()
      UIAccessibility.post(notification: .layoutChanged, argument: field)
    }

    private var field: UISearchTextField? {
      var current: UIViewController? = self
      while let controller = current {
        if let search = controller.navigationItem.searchController {
          return search.searchBar.searchTextField
        }
        current = controller.parent
      }
      return nil
    }
  }
}

/// Where the options of an open choice sheet stand, as either input gives it.
struct SheetStatus {
  let options: [ResolvedOption]
  let busy: Bool
  let optionsError: OptionsError?
  /// Why there is nothing to offer.
  let notice: InputText?
  let noMatchesText: String?
  let loadedText: String?
  /// What the sheet adds to a menu: the project's own views, the count of clearings and the size.
  let sheetBody: ResolvedSheetBody?

  init(_ select: ResolvedSelect) {
    options = select.options
    busy = select.busy
    optionsError = select.optionsError
    notice = select.sheetNotice
    noMatchesText = select.noMatchesText
    loadedText = select.loadedText
    sheetBody = select.sheetBody
  }

  init(_ group: ResolvedCheckboxGroup, _ sheet: ResolvedChoiceSheet) {
    options = group.options.map(\.option)
    busy = group.busy
    optionsError = group.optionsError
    notice = sheet.notice
    noMatchesText = sheet.noMatchesText
    loadedText = sheet.loadedText
    sheetBody = sheet.body
  }

  /// The project's view for `nothing`; `nil` where it has none.
  func ownNode(_ nothing: SheetNothing) -> ResolvedNode? {
    switch nothing {
    case .noMatches: sheetBody?.noMatches
    case .empty: sheetBody?.empty
    }
  }

  /// What the sheet says when it lists nothing: the engine's `noMatchesText` for a query that matches no option, else
  /// its notice, why it has none to offer. A query can't have missed options that still load, or that failed to. A
  /// query of only spaces is no query, as the matcher reads it.
  func emptyText(query: String) -> String? {
    let unanswered = options.isEmpty && (busy || optionsError != nil)
    let searching = !OptionSearch.shared.isEmpty(query: query)
    return searching && !unanswered ? noMatchesText : notice?.words
  }

  /// Which of the project's own views stands where the list was (#5176): `nil` while the sheet lists some. The engine
  /// gives an `empty` view only once the options loaded, so loading and failed ones are not asked about here.
  func nothing(_ matches: [ResolvedOption], query: String) -> SheetNothing? {
    if options.isEmpty { return .empty }
    return matches.isEmpty && !OptionSearch.shared.isEmpty(query: query) ? .noMatches : nil
  }

  /// Where the options stand, for VoiceOver: that they failed to load, else why there is none; `nil` for options that
  /// are there.
  var statusText: String? {
    if let error = optionsError { return error.message.words }
    return options.isEmpty ? notice?.words : nil
  }

  /// That the query matched none of the options there are, for VoiceOver; `nil` while it lists some or has none to
  /// search.
  func missedText(_ matches: [ResolvedOption]) -> String? {
    matches.isEmpty && !options.isEmpty ? noMatchesText : nil
  }
}

/// Why a choice sheet lists nothing, where a project can draw a view of its own.
enum SheetNothing {
  /// The options are there and the search finds none.
  case noMatches
  /// The options loaded and there are none.
  case empty
}

/// A project's own view for a list with nothing in it, in the middle of the room there is. It scrolls only when the
/// keyboard leaves it too little, so its buttons stay reachable.
private struct OwnNothing: View {
  let node: ResolvedNode

  var body: some View {
    ViewThatFits(in: .vertical) {
      drawn.frame(maxWidth: .infinity, maxHeight: .infinity)
      ScrollView { drawn.frame(maxWidth: .infinity) }
    }
  }

  private var drawn: some View {
    NodeView(node: node, placement: .standalone).equatable()
  }
}

/// The rows of a choice sheet, else why there are none, and the options error with its retry under them. While the
/// options reload the rows stay, dimmed.
struct ChoiceSheetList<Row: View>: View {
  let status: SheetStatus
  let matches: [ResolvedOption]
  let query: String
  @ViewBuilder let row: (ResolvedOption) -> Row

  var body: some View {
    VStack(spacing: 0) {
      if let own = status.nothing(matches, query: query).flatMap(status.ownNode) {
        OwnNothing(node: own)
      } else if matches.isEmpty, let empty = status.emptyText(query: query) {
        Text(verbatim: empty)
          .foregroundStyle(.primary)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        List(matches, id: \.value) { option in
          row(option)
        }
        .busyOptions(status.busy)
      }
      if let error = status.optionsError {
        OptionsErrorView(error: error).padding()
      }
    }
  }
}
