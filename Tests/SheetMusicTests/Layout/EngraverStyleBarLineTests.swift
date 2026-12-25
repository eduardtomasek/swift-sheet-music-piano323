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

    /// The example's lines, with `replacing` applied to its MusicXML first.
    private static func systems(
        _ engraver: EngraverStyle, width: CGFloat = 700, replacing: [(String, String)] = [],
    ) throws -> [LayoutSystem] {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../../docs/fork/examples/bar-lines-and-endings.musicxml").standardized
        var xml = try String(contentsOf: url, encoding: .utf8)
        for (old, new) in replacing {
            try #require(xml.contains(old))
            xml = xml.replacingOccurrences(of: old, with: new)
        }
        return try LayoutEngine.layout(
            score: MusicXMLParser.parse(Data(xml.utf8)),
            options: ScoreViewOptions(
                staffSize: sp * 4, includeTitleFrame: false, measureNumbers: .hidden, engraver: engraver,
            ),
            availableWidth: width,
        ).systems
    }

    private static func system(_ engraver: EngraverStyle) throws -> LayoutSystem {
        let systems = try systems(engraver)
        try #require(systems.count == 1)
        return systems[0]
    }

    /// The ink of a line's repeat endings.
    private static func endings(_ system: LayoutSystem) -> [CGRect] {
        system.spanners.compactMap { element in
            guard case let .spannerSegment(.volta, from, to, left, right, _, _, label, _) = element
            else { return nil }
            return SpannerGeometry.voltaInk(
                from: from, to: to, continuesLeft: left, continuesRight: right, label: label, sp: sp,
            )
        }
    }

    /// The boxes of a line's chord symbols or tempo marks.
    private static func boxes(_ kind: ShapeItemKind, _ system: LayoutSystem) -> [CGRect] {
        let metrics = StaffMetrics(staffSize: sp * 4)
        return system.measures.flatMap { measure in
            measure.elements.filter { LayoutElementShape.kind(of: $0) == kind }.compactMap {
                LayoutElementShape.shape(for: $0, id: 0, xOffset: measure.origin.x, metrics: metrics)?.bbox
            }
        }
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

    @Test("both strokes of a double bar line run through the piano")
    func doubleBarLineJoins() throws {
        let system = try #require(try Self.systems(.abcjs, replacing: [("light-heavy", "light-light")]).first)
        #expect(Self.joins(system).suffix(2).map(\.width) == Array(repeating: Self.sp * 0.15, count: 2))
    }

    @Test("a repeat ending stands over the chord symbols, all endings in one row")
    func endingsOverChordSymbols() throws {
        func measured(_ engraver: EngraverStyle) throws -> (bottoms: [CGFloat], gap: CGFloat) {
            let system = try Self.system(engraver)
            let bottoms = Self.endings(system).map(\.maxY)
            return try (bottoms, #require(Self.boxes(.harmony, system).map(\.minY).min()) - #require(bottoms.max()))
        }
        let abcjs = try measured(.abcjs)
        #expect(abcjs.bottoms.count == 2)
        #expect(Set(abcjs.bottoms.map { ($0 * 100).rounded() }).count == 1)
        #expect(abcjs.gap > 0)
        #expect(try measured(.museScore).gap < 0)
    }

    @Test("an ending over a line break stands over the chord symbols of both lines")
    func endingOverLineBreak() throws {
        let systems = try Self.systems(.abcjs, width: 340, replacing: [
            (#"<ending number="1" type="stop"/>"#, ""), (#"<ending number="2" type="start"/>"#, ""),
            (#"<ending number="2" type="stop"/>"#, #"<ending number="1" type="stop"/>"#),
        ])
        let lines = systems.filter { !Self.endings($0).isEmpty }
        #expect(lines.count == 2)
        for line in lines {
            let bottom = try #require(Self.endings(line).map(\.maxY).max())
            #expect(try bottom < #require(Self.boxes(.harmony, line).map(\.minY).min()))
        }
    }

    @Test("a tempo mark at an ending's first note stays clear of its bracket")
    func tempoClearOfEnding() throws {
        let tempo = #"<direction placement="above"><direction-type><metronome><beat-unit>quarter</beat-unit>"#
            + #"<per-minute>60</per-minute></metronome></direction-type></direction>"#
        let start = #"<barline location="left"><ending number="1" type="start"/></barline>"#
        let system = try #require(try Self.systems(.abcjs, replacing: [(start, start + tempo)]).first)
        let marks = Self.boxes(.tempo, system)
        #expect(marks.count == 2)
        for ending in Self.endings(system) {
            #expect(marks.allSatisfy { !$0.intersects(ending) })
        }
    }
}
