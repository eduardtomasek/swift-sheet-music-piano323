import Foundation
import SheetMusicCore
import SheetMusicFoundation
@testable import SheetMusicLayout
import SheetMusicMusicXML
import Testing

/// Bar lines and repeat endings in `EngraverStyle.abcjs`, on a voice with a piano (`docs/fork/examples`).
@Suite("Engraver style, bar lines and repeat endings")
struct EngraverStyleBarLineTests {
    private let _installFontMetrics = TestSupport.installFontMetrics

    private static let sp: CGFloat = 8

    private static func system(_ engraver: EngraverStyle) throws -> LayoutSystem {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../../docs/fork/examples/bar-lines-and-endings.musicxml").standardized
        let systems = try LayoutEngine.layout(
            score: MusicXMLParser.parse(Data(contentsOf: url)),
            options: ScoreViewOptions(
                staffSize: sp * 4, includeTitleFrame: false, measureNumbers: .hidden, engraver: engraver,
            ),
            availableWidth: 700,
        ).systems
        try #require(systems.count == 1)
        return systems[0]
    }

    /// The upright strokes between staves, in system coordinates.
    private static func joins(_ system: LayoutSystem) -> [(x: CGFloat, top: CGFloat, bottom: CGFloat, width: CGFloat)] {
        system.measures.flatMap { measure in
            measure.elements.compactMap { element in
                guard case let .ledgerLine(from, to, width) = element, from.x == to.x else { return nil }
                return (measure.origin.x + from.x, from.y, to.y, width)
            }
        }
    }

    @Test("bar lines run through both staves of the piano and stop at the voice")
    func barLinesJoinOnePart() throws {
        let system = try Self.system(.abcjs)
        let joins = Self.joins(system)
        let staves = system.staffOrigins.map(\.y)
        try #require(staves.count == 3)
        for join in joins {
            #expect(abs(join.top - (staves[1] + Self.sp * 4)) < 0.01)
            #expect(abs(join.bottom - staves[2]) < 0.01)
        }
        // A start repeat, an end repeat and the final bar line have two strokes each, one of them thick; the three
        // plain ones have one.
        let thick = Self.sp * BarLineGeometry.thickThicknessSp
        #expect(joins.count == 9)
        #expect(joins.count { $0.width == thick } == 3)
        // Each stroke continues one of the staff's own.
        let bars = system.measures.flatMap { measure in
            measure.elements.compactMap { element -> CGFloat? in
                guard case let .barLine(_, origin, _, _, _) = element else { return nil }
                return measure.origin.x + origin.x
            }
        }
        #expect(joins.allSatisfy { join in bars.contains { abs($0 - join.x) <= Self.sp * 0.4 + 0.01 } })
        #expect(try Self.joins(Self.system(.museScore)).isEmpty)
    }

    @Test("a repeat ending stands over the chord symbols, all endings in one row")
    func endingsOverChordSymbols() throws {
        func measured(_ engraver: EngraverStyle) throws -> (endings: [CGFloat], gap: CGFloat) {
            let system = try Self.system(engraver)
            let endings = system.spanners.compactMap { element -> CGFloat? in
                guard case let .spannerSegment(.volta, from, to, left, right, _, _, label, _) = element
                else { return nil }
                return SpannerGeometry.voltaInk(
                    from: from, to: to, continuesLeft: left, continuesRight: right, label: label, sp: Self.sp,
                ).maxY
            }
            let metrics = StaffMetrics(staffSize: Self.sp * 4)
            let symbols = system.measures.flatMap(\.elements).filter { if case .harmony = $0 { true } else { false } }
                .compactMap { LayoutElementShape.shape(for: $0, id: 0, xOffset: 0, metrics: metrics)?.bbox?.minY }
            return try (endings, #require(symbols.min()) - #require(endings.max()))
        }
        let abcjs = try measured(.abcjs)
        #expect(abcjs.endings.count == 2)
        #expect(Set(abcjs.endings.map { ($0 * 100).rounded() }).count == 1)
        #expect(abcjs.gap > 0)
        #expect(try measured(.museScore).gap < 0)
    }
}
