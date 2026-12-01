import CoreText
import KarnakCore
import SwiftUI
import UIKit

// Pass explicit traits so a Dynamic Type change can remeasure the same tree.
func textPoints(sp value: Float, traits: UITraitCollection) -> CGFloat {
  UIFontMetrics(forTextStyle: .body).scaledValue(for: CGFloat(value), compatibleWith: traits)
}

func fontWeight(_ weight: Int32) -> Font.Weight {
  switch weight {
  case ..<150: .ultraLight
  case ..<250: .thin
  case ..<350: .light
  case ..<450: .regular
  case ..<550: .medium
  case ..<650: .semibold
  case ..<750: .bold
  case ..<850: .heavy
  default: .black
  }
}

func tracking(em value: Float, fontPoints: CGFloat) -> CGFloat {
  CGFloat(value) * fontPoints
}

// The caller scales once with textPoints; fixedSize prevents SwiftUI scaling again.
func resolvedFont(scaledPoints: CGFloat, weight: Int32, italic: Bool) -> Font {
  let weighted = Font.system(size: scaledPoints).weight(fontWeight(weight))
  return italic ? weighted.italic() : weighted
}

/// `font` at `scaledPoints`: its theme face when `postScriptName` names one that is registered,
/// else the system font at the same size and weight (`docs/theme.md`, Fonts: never invisible).
/// A registered face is one file, so the requested weight and italic are applied only where
/// the face doesn't already have them.
/// A style with `tabularFigures` draws its digits at one width (`Font.monospacedDigit()`, OpenType `tnum`).
func resolvedFont(_ font: ResolvedFont, scaledPoints: CGFloat, postScriptName: String?) -> Font {
  let drawn = faceOf(font, scaledPoints: scaledPoints, postScriptName: postScriptName)
  return font.tabularFigures ? drawn.monospacedDigit() : drawn
}

private func faceOf(_ font: ResolvedFont, scaledPoints: CGFloat, postScriptName: String?) -> Font {
  guard let name = postScriptName, let face = font.face else {
    return resolvedFont(scaledPoints: scaledPoints, weight: font.weight, italic: font.italic)
  }
  var custom = Font.custom(name, fixedSize: scaledPoints)
  if fontWeight(font.weight) != fontWeight(face.weight) {
    custom = custom.weight(fontWeight(font.weight))
  }
  return font.italic && !face.italic ? custom.italic() : custom
}

/// What a typography token's `UIFont` is made of, kept as plain values so a text style stays `Sendable`.
struct UIFontTraits: Equatable, Sendable {
  let weight: Int32
  let italic: Bool
  let tabularFigures: Bool
  /// The weight and italic of the theme face that serves the token, if it has one.
  let faceWeight: Int32?
  let faceItalic: Bool

  init(_ font: ResolvedFont) {
    weight = font.weight
    italic = font.italic
    tabularFigures = font.tabularFigures
    faceWeight = font.face?.weight
    faceItalic = font.face?.italic ?? false
  }
}

/// The `UIFont` of `resolvedFont(_:scaledPoints:postScriptName:)`, for what UIKit draws: the face registered as
/// `postScriptName` at `points`, its weight and italic added only where the face lacks them, else the system font at
/// the same size and weight; digits at one width for `tabularFigures`.
func resolvedUIFont(_ traits: UIFontTraits, points: CGFloat, postScriptName: String?) -> UIFont {
  let named = postScriptName.flatMap { UIFont(name: $0, size: points) }
  let base = named ?? .systemFont(ofSize: points, weight: uiFontWeight(traits.weight))
  var descriptor = base.fontDescriptor
  let addsItalic = traits.italic && (named == nil || !traits.faceItalic)
  let italicTraits = descriptor.symbolicTraits.union(.traitItalic)
  if addsItalic, let italic = descriptor.withSymbolicTraits(italicTraits) {
    descriptor = italic
  }
  let wanted = fontWeight(traits.weight)
  let faceWeightDiffers = traits.faceWeight.map { fontWeight($0) != wanted } ?? false
  if named != nil, faceWeightDiffers {
    let weight: [UIFontDescriptor.TraitKey: Any] = [.weight: uiFontWeight(traits.weight)]
    descriptor = descriptor.addingAttributes([.traits: weight])
  }
  if traits.tabularFigures {
    let monospaced: [UIFontDescriptor.FeatureKey: Int] = [
      .type: kNumberSpacingType, .selector: kMonospacedNumbersSelector,
    ]
    descriptor = descriptor.addingAttributes([.featureSettings: [monospaced]])
  }
  return UIFont(descriptor: descriptor, size: points)
}

private func uiFontWeight(_ weight: Int32) -> UIFont.Weight {
  switch fontWeight(weight) {
  case .ultraLight: .ultraLight
  case .thin: .thin
  case .light: .light
  case .medium: .medium
  case .semibold: .semibold
  case .bold: .bold
  case .heavy: .heavy
  case .black: .black
  default: .regular
  }
}
