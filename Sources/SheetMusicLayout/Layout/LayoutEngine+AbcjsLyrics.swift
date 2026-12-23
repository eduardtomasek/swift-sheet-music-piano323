#if canImport(CoreGraphics)
    import CoreGraphics
#endif
import SheetMusicCore
import SheetMusicFoundation

// Lyrics in `EngraverStyle.abcjs`: no syllable reaches over the brace.

extension LayoutEngine {
    /// Moves a syllable that would start left of the system's first staff line, over the brace, to where the staff
    /// begins — as far as the next syllable of its row leaves room. Before the hyphens are emitted: they run between
    /// the syllables' final edges.
    static func keepLyricsOffBrace(in untranslated: inout [UntranslatedMeasure], metrics: StaffMetrics) {
        guard !untranslated.isEmpty else { return }
        for staff in untranslated[0].perStaffElements.keys {
            // Every syllable's left edge by row, the second bar's too: a long word may reach over the bar line.
            var edges: [(verse: Int, center: CGFloat, left: CGFloat)] = []
            var offset: CGFloat = 0
            for measure in untranslated.prefix(2) {
                offset += measure.leadingGap
                for case let .textMark(.lyrics(_, verse, _, _, properties), text, origin, rich)
                    in measure.perStaffElements[staff] ?? []
                {
                    let width = lyricsTextWidth(text, properties: properties, rich: rich, metrics: metrics)
                    edges.append((verse, offset + origin.x, offset + origin.x - width / 2))
                }
                offset += measure.width
            }
            for (i, element) in (untranslated[0].perStaffElements[staff] ?? []).enumerated() {
                guard case let .textMark(kind, text, origin, rich) = element,
                      case let .lyrics(_, verse, _, _, properties) = kind
                else { continue }
                let width = lyricsTextWidth(text, properties: properties, rich: rich, metrics: metrics)
                let next = edges.filter { $0.verse == verse && $0.center > origin.x + 0.01 }.map(\.left).min()
                let room = next.map { $0 - metrics.sp * 0.6 - width / 2 } ?? .infinity
                let minX = min(width / 2 + metrics.sp * 0.3, room)
                guard origin.x < minX else { continue }
                untranslated[0].perStaffElements[staff]?[i] = .textMark(
                    kind: kind, text: text, origin: CGPoint(x: minX, y: origin.y), richText: rich,
                )
                if let elements = untranslated[0].perStaffElements[staff] {
                    untranslated[0].perStaffElements[staff] = followMovedSyllable(
                        elements, row: element.textPlacement?.row, oldRight: origin.x + width / 2,
                        dx: minX - origin.x, next: next, metrics: metrics,
                    )
                }
            }
        }
    }

    /// What `placeMeasureElements` drew from a syllable's old right edge, after the syllable moved right by `dx`: its
    /// melisma rule starts that much later and ends where it did, and the hyphens before `next` keep to the middle of
    /// the narrower gap. A rule the syllable now covers whole keeps no length.
    private static func followMovedSyllable(
        _ elements: [LayoutElement], row: LyricRow?, oldRight: CGFloat, dx: CGFloat, next: CGFloat?,
        metrics: StaffMetrics,
    ) -> [LayoutElement] {
        elements.map { element in
            guard element.textPlacement?.row == row else { return element }
            switch element {
            case let .lyricsMelisma(from, to, placement)
                where abs(from.x - oldRight - metrics.sp * 0.25) < metrics.sp * 0.05:
                return .lyricsMelisma(
                    fromOrigin: CGPoint(x: min(from.x + dx, to.x), y: from.y), toOrigin: to, placement: placement,
                )
            case let .lyricHyphen(from, to, placement) where from.x >= oldRight - metrics.sp && to.x <= (next ?? 0):
                return .lyricHyphen(
                    fromOrigin: CGPoint(x: from.x + dx / 2, y: from.y), toOrigin: CGPoint(x: to.x + dx / 2, y: to.y),
                    placement: placement,
                )
            default:
                return element
            }
        }
    }
}
