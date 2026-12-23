#if canImport(CoreGraphics)
    import CoreGraphics
#endif
import SheetMusicCore
import SheetMusicFoundation

// Pedal lines in `EngraverStyle.abcjs`: unbroken from the first note of a pedal to the first note after it.

extension LayoutEngine {
    /// A pedal change on a bar line ends where the next pedal begins, under the next measure's first note, so the line
    /// runs on through the bar line and only notches there. `endTick` -1 names that place (`endX`).
    static func joiningNextPedal(_ anchor: SpannerAnchor) -> SpannerAnchor {
        guard anchor.kind == .pedal, anchor.endTick == 0, anchor.lineProperties?.endHook == .hook45 else {
            return anchor
        }
        var joined = anchor
        joined.endMeasure += 1
        joined.endTick = -1
        return joined
    }

    /// Where a line cut by a system break starts and ends, system-local: the margin, or for an abcjs pedal the first
    /// and the last bar's own edge.
    static func continuationEdges(
        of anchor: SpannerAnchor, in untranslated: [UntranslatedMeasure], at xOffsets: [CGFloat], width: CGFloat,
        metrics: StaffMetrics,
    ) -> (left: CGFloat, right: CGFloat) {
        guard anchor.kind == .pedal, metrics.engraver == .abcjs, let first = xOffsets.first, let last = xOffsets.last,
              let lastMeasure = untranslated.last
        else { return (metrics.sp * 2, width - metrics.sp * 2) }
        return (first, last + lastMeasure.width)
    }
}
