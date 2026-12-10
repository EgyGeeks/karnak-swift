import KarnakCore
import SwiftUI
import UIKit

/// `text`: a resolved paragraph as `Text(AttributedString)` (`docs/renderer-contract.md`,
/// `text`). It follows Dynamic Type from the environment, remeasuring the same tree when the
/// setting changes, and never shrinks to fit. Overflow past `maxLines` ends with an ellipsis.
/// Link runs are links: activating one sends `click` through the `openURL` environment, and
/// VoiceOver reaches them with the links rotor. An empty paragraph draws no glyphs but keeps
/// one line of its font, and its semantics: it is hidden from VoiceOver only without a label.
struct ParagraphView: View {
  /// The paragraph.
  let paragraph: ResolvedParagraph
  /// Whether the node has its own accessibility label, which an empty paragraph keeps.
  var isLabelled = false
  /// Where the lines start, in place of the paragraph's own `textAlign`: a text field's placeholder takes its
  /// field's alignment (``FieldTextLayout``).
  var alignment: TextAlignment?
  /// The text node's `elapsed` handle, raised once when a countdown of the paragraph reaches zero.
  var elapsed: ActionHandle?
  @Environment(\.karnakFonts) private var fonts

  var body: some View {
    ThemedParagraph(
      paragraph: paragraph, isLabelled: isLabelled, alignment: alignment, elapsed: elapsed,
      fonts: fonts ?? .unavailable)
  }
}

/// The paragraph drawn with the theme fonts that are ready. It observes the registry, so the
/// same tree is drawn again in a theme font as soon as the font is registered.
private struct ThemedParagraph: View {
  let paragraph: ResolvedParagraph
  let isLabelled: Bool
  let alignment: TextAlignment?
  let elapsed: ActionHandle?
  let fonts: ThemeFontRegistry
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Environment(\.karnakActions) private var actions
  @Environment(\.karnakScreenLocale) private var locale
  @Environment(\.karnakStandsStill) private var standsStill
  @State private var watch = ElapsedWatch()

  var body: some View {
    if let tick = Countdown(paragraph) {
      TimelineView(CountdownSchedule(countdown: tick, isHeld: standsStill)) { timeline in
        let nowMillis = Int64((timeline.date.timeIntervalSince1970 * 1000).rounded())
        content(nowMillis: nowMillis)
          .onChange(of: nowMillis, initial: true) { _, now in raiseElapsed(at: now) }
      }
      // A new timeline once it is shown again: the held one may still give the date it was held at, and a countdown that
      // ended before it was first shown would count as seen with time left.
      .id(standsStill)
    } else {
      content(nowMillis: nil)
    }
  }

  private func raiseElapsed(at nowMillis: Int64) {
    guard let elapsed, watch.elapsed(paragraph, at: nowMillis, standsStill: standsStill) else {
      return
    }
    actions.event(elapsed, payload: elapsedPayload, byUser: false)
  }

  private func content(nowMillis: Int64?) -> some View {
    let traits = UITraitCollection(
      preferredContentSizeCategory: UIContentSizeCategory(dynamicTypeSize))
    let styled = StyledParagraph(
      paragraph, traits: traits, postScriptName: fonts.postScriptName(for:), nowMillis: nowMillis,
      locale: locale)
    return text(styled, layer: .base)
      .modifier(WrittenText(written: paragraph.isRecased ? paragraph.written(at: nowMillis) : nil))
      .overlay { gradientLayers(nowMillis: nowMillis, traits: traits) }
      .tint(styled.linkColor)
      .environment(
        \.openURL,
        OpenURLAction { url in
          guard let handle = styled.handle(for: url) else { return .discarded }
          actions.click(handle)
          return .handled
        })
  }

  /// One gradient per run that has a paint, shown through the run's own glyphs. A paragraph without a painted run
  /// draws no layer at all: an empty stack is still an accessibility node, without a frame, that takes the node's
  /// label with the text.
  @ViewBuilder
  private func gradientLayers(nowMillis: Int64?, traits: UITraitCollection) -> some View {
    let painted = paragraph.runs.indices.filter { paragraph.runs[$0].paint != nil }
    if !painted.isEmpty {
      ZStack {
        ForEach(painted, id: \.self) { index in
          let styled = StyledParagraph(
            paragraph, traits: traits, postScriptName: fonts.postScriptName(for:),
            nowMillis: nowMillis, layer: .gradientRun(index), locale: locale)
          if let paint = paragraph.runs[index].paint {
            PaintedFill(from: nil, to: .of(paint), shape: NodeShape(radius: 0))
              .mask { text(styled, layer: .gradientRun(index)) }
          }
        }
      }
      .allowsHitTesting(false)
      .accessibilityHidden(true)
    }
  }

  private func text(_ styled: StyledParagraph, layer: TextLayer) -> some View {
    Group {
      if paragraph.runs.isEmpty {
        // A zero-width space: one line of the base font and no glyphs, with nothing to read
        // unless the node has a label.
        Text(verbatim: "\u{200B}").font(styled.font)
          .frame(height: styled.emptyLineHeight)
          .accessibilityHidden(!isLabelled)
      } else {
        RunBoxes.text(styled)
      }
    }
    .lineLimit(paragraph.maxLines.map { Int($0.int32Value) })
    .truncationMode(.tail)
    .multilineTextAlignment(alignment ?? textAlignment(paragraph.textAlign))
    .lineSpacing(styled.lineSpacing)
    .padding(.vertical, styled.edgeSpacing)
    // `minLines` lines of the drawn line height, which follows Dynamic Type with the text.
    .modifier(
      MinimumHeight(points: paragraph.minLines.map { CGFloat($0.int32Value) * styled.lineHeight })
    )
  }
}

/// Reserves at least `points` of height, with the content at the top; nothing without a minimum,
/// so a text without `minLines` is laid out exactly as before.
private struct MinimumHeight: ViewModifier {
  let points: CGFloat?

  func body(content: Content) -> some View {
    if let points {
      content.frame(minHeight: points, alignment: .topLeading)
    } else {
      content
    }
  }
}
