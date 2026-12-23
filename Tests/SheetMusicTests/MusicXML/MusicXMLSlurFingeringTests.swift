import Foundation
@testable import SheetMusicCore
@testable import SheetMusicMusicXML
import Testing

struct MusicXMLSlurFingeringTests {
    private static func note(
        _ step: String, _ notations: String = "", voice: Int = 1, staff: Int = 1, extra: String = "",
    ) -> String {
        """
        <note>\(extra)<pitch><step>\(step)</step><octave>4</octave></pitch><duration>1</duration>\
        <voice>\(voice)</voice>\
        <type>quarter</type><staff>\(staff)</staff><notations>\(notations)</notations></note>
        """
    }

    private static func slur(_ type: String, _ number: Int = 1) -> String {
        "<slur type=\"\(type)\" number=\"\(number)\"/>"
    }

    private static func measures(_ bodies: String...) throws -> [[Measure]] {
        let xml = """
        <score-partwise><part-list><score-part id="P1"><part-name>P</part-name></score-part></part-list><part id="P1">
        \(bodies.enumerated().map { index, body in
            "<measure number=\"\(index + 1)\">" + (index == 0
                ? "<attributes><divisions>1</divisions><time><beats>4</beats><beat-type>4</beat-type></time>"
                + "<staves>2</staves></attributes>"
                : "") + body + "</measure>"
        }.joined())
        </part></score-partwise>
        """
        return try MusicXMLParser.parse(Data(xml.utf8)).parts[0].staves.map { Array($0.measures) }
    }

    private static func chords(_ measure: Measure, voice: Int = 0) -> [Chord] {
        measure.voices[voice].elements.compactMap { if case let .chord(chord) = $0 { chord } else { nil } }
    }

    private static func allSlurs(_ staves: [[Measure]]) -> [Spanner] {
        staves.joined().flatMap { measure in measure.voices.indices.flatMap { chords(measure, voice: $0) } }
            .flatMap(\.spanners)
    }

    @Test func fingeringsAttachToTheirOwnNotes() throws {
        let finger: (String) -> String = { "<technical><fingering>\($0)</fingering></technical>" }
        let staves = try Self.measures(
            Self.note("C", finger("1")) + Self.note("E", finger("3"), extra: "<chord/>") + Self.note("G"))
        let chords = Self.chords(staves[0][0])
        #expect(chords[0].notes.map { $0.fingerings.map(\.text) } == [["1"], ["3"]])
        #expect(chords[1].notes.first?.fingerings.isEmpty == true)
    }

    @Test func slurWithinAMeasure() throws {
        let staves = try Self.measures(
            Self.note("C") + Self.note("D", Self.slur("start")) + Self.note("E") + Self.note("F", Self.slur("stop")))
        let chords = Self.chords(staves[0][0])
        #expect(chords.map(\.spanners.count) == [0, 1, 0, 0])
        #expect(chords[1].spanners[0].kind == .slur)
        #expect(chords[1].spanners[0].nextMeasuresOffset == 0)
        #expect(chords[1].spanners[0].nextFractionsOffset == Fraction(numerator: 1, denominator: 2))
    }

    @Test func slurAcrossABarLineCountsBackWithinTheMeasure() throws {
        let staves = try Self.measures(
            Self.note("C") + Self.note("D") + Self.note("E") + Self.note("F", Self.slur("start")),
            Self.note("G", Self.slur("stop")) + Self.note("A"))
        let slur = try #require(Self.chords(staves[0][0])[3].spanners.first)
        #expect(slur.nextMeasuresOffset == 1)
        #expect(slur.nextFractionsOffset == Fraction(numerator: -3, denominator: 4))
    }

    @Test func aChordMayEndOneSlurAndBeginTheNext() throws {
        let staves = try Self.measures(
            Self.note("C", Self.slur("start")) + Self.note("D", Self.slur("start") + Self.slur("stop"))
                + Self.note("E", Self.slur("stop")))
        #expect(Self.chords(staves[0][0]).map(\.spanners.count) == [1, 1, 0])
    }

    @Test func slursOnTwoStavesKeepToTheirOwn() throws {
        let staves = try Self.measures(
            Self.note("C", Self.slur("start", 1)) + Self.note("D", Self.slur("stop", 1))
                + "<backup><duration>2</duration></backup>"
                + Self.note("E", Self.slur("start", 2), voice: 5, staff: 2)
                + Self.note("F", Self.slur("stop", 2), voice: 5, staff: 2))
        #expect(Self.chords(staves[0][0]).map(\.spanners.count) == [1, 0])
        #expect(Self.chords(staves[1][0]).map(\.spanners.count) == [1, 0])
    }

    @Test func aStopWrittenBeforeItsStartInAnotherVoicePairs() throws {
        let staves = try Self.measures(
            Self.note("C") + Self.note("D", Self.slur("stop")) + "<backup><duration>2</duration></backup>"
                + Self.note("E", Self.slur("start"), voice: 2))
        #expect(Self.chords(staves[0][0], voice: 1)[0].spanners.first?.nextFractionsOffset
            == Fraction(numerator: 1, denominator: 4))
    }

    @Test func unpairedCrossStaffAndGraceSlursDrop() throws {
        let unpaired = try Self.measures(Self.note("C", Self.slur("stop")) + Self.note("D", Self.slur("start")))
        #expect(Self.allSlurs(unpaired).isEmpty)
        let crossStaff = try Self.measures(
            Self.note("C", Self.slur("start")) + Self.note("D", Self.slur("stop"), staff: 2))
        #expect(Self.allSlurs(crossStaff).isEmpty)
        let grace = "<note><grace/><pitch><step>B</step><octave>4</octave></pitch><voice>1</voice>"
            + "<type>eighth</type><notations>\(Self.slur("start"))</notations></note>"
        let onGrace = try Self.measures(
            Self.note("C") + grace + Self.note("D", Self.slur("stop")) + "<backup><duration>2</duration></backup>"
                + Self.note("E", Self.slur("start"), voice: 2))
        #expect(Self.allSlurs(onGrace).isEmpty)
    }
}
