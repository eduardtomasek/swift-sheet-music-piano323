#if canImport(CoreGraphics)
    import CoreGraphics
#endif
import SheetMusicCore
import SheetMusicFoundation

// Bar lines in `EngraverStyle.abcjs`: they run through all staves of one instrument.

extension LayoutEngine {
    /// The strokes between two neighboring staves of one part, where both have the same bar line at the same x. The
    /// staves keep their own bar lines, repeat dots included, so nothing that reads those changes. The strokes are
    /// plain lines, which is all `.ledgerLine` is to a renderer.
    ///
    /// `elements` is one bar in system coordinates, `staves` its drawn staves from the top down: the part each belongs
    /// to and the ends of its bar lines.
    static func barLineJoins(
        in elements: [LayoutElement], staves: [(part: Int, top: CGFloat, bottom: CGFloat)], metrics: StaffMetrics,
    ) -> [LayoutElement] {
        guard metrics.engraver == .abcjs else { return [] }
        var bars: [(subtype: String?, x: CGFloat, y: CGFloat)] = []
        for case let .barLine(subtype, origin, _, _, _) in elements {
            bars.append((subtype, origin.x, origin.y))
        }
        return zip(staves, staves.dropFirst()).flatMap { upper, lower -> [LayoutElement] in
            guard upper.part == lower.part else { return [] }
            let below = bars.filter { $0.y > lower.top && $0.y < lower.bottom }
            return bars.filter { bar in
                bar.y > upper.top && bar.y < upper.bottom
                    && below.contains { $0.subtype == bar.subtype && abs($0.x - bar.x) < 0.01 }
            }.flatMap { bar in
                BarLineGeometry.strokes(subtype: bar.subtype, sp: metrics.sp).map { stroke in
                    .ledgerLine(
                        from: CGPoint(x: bar.x + stroke.dx, y: upper.bottom),
                        to: CGPoint(x: bar.x + stroke.dx, y: lower.top), thickness: stroke.width,
                    )
                }
            }
        }
    }
}
