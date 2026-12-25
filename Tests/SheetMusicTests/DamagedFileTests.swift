import Foundation
@testable import SheetMusicCore
@testable import SheetMusicMSCX
@testable import SheetMusicMusicXML
import SheetMusicXMLTools
import Testing

/// Damaged files must be refused with an error, or read without the damaged part. A regression here does not fail one
/// expectation: it ends the whole test process.
struct DamagedMusicXMLTests {
    private func parse(
        attributes: String = "<divisions>1</divisions>",
        instrument: String = "",
        note: String = "<pitch><step>C</step><octave>4</octave></pitch><duration>1</duration><type>quarter</type>",
        noteAttributes: String = "",
    ) throws -> Score {
        try MusicXMLParser.parse(Data("""
        <score-partwise version="4.0"><part-list><score-part id="P1"><part-name>A</part-name>
        <score-instrument id="I1"><instrument-name>A</instrument-name></score-instrument>
        <midi-instrument id="I1">\(instrument)</midi-instrument></score-part></part-list>
        <part id="P1"><measure number="1"><attributes>\(attributes)</attributes>
        <note\(noteAttributes)>\(note)</note></measure></part></score-partwise>
        """.utf8))
    }

    private func firstChord(_ score: Score) -> Chord? {
        for element in score.parts[0].staves[0].measures[0].voices[0].elements.values {
            if case let .chord(chord) = element { return chord }
        }
        return nil
    }

    @Test(arguments: [
        "<step>C</step><alter>1e30</alter><octave>4</octave>",
        "<step>C</step><alter>nan</alter><octave>4</octave>",
        "<step>C</step><octave>9223372036854775807</octave>",
    ])
    func refusesAnImpossiblePitch(pitch: String) {
        #expect(throws: SheetMusicError.self) {
            try parse(note: "<pitch>\(pitch)</pitch><duration>1</duration><type>quarter</type>")
        }
    }

    @Test(arguments: [
        "<divisions>9223372036854775807</divisions>",
        "<divisions>1</divisions><time><beats>4</beats><beat-type>0</beat-type></time>",
        "<divisions>1</divisions><staves>2000000000</staves>",
        "<divisions>1</divisions><key><fifths>-9223372036854775808</fifths></key>",
    ])
    func refusesImpossibleAttributes(attributes: String) {
        #expect(throws: SheetMusicError.self) { try parse(attributes: attributes) }
    }

    @Test func reportsTheElementButNotItsText() throws {
        let error = #expect(throws: SheetMusicError.self) {
            try parse(attributes: "<divisions>9223372036854775807</divisions>")
        }
        guard case let .malformedScore(fault) = error else {
            Issue.record("unexpected error")
            return
        }
        #expect(fault.code == "musicxml.number.outOfRange")
        #expect(fault.location == "divisions")
    }

    @Test(arguments: [("1e30", 127), ("inf", 127), ("-1e30", 0), ("50", 64)])
    func clampsVolumeAndPan(text: String, volume: Int) throws {
        let score = try parse(instrument: "<volume>\(text)</volume><pan>\(text)</pan>")
        #expect(score.parts[0].instrument.channel.volume == volume)
        #expect((0 ... 127).contains(score.parts[0].instrument.channel.pan))
    }

    @Test(arguments: ["1e30", "nan", "inf", "-5"])
    func ignoresAnImpossibleLoudness(dynamics: String) throws {
        #expect(try firstChord(parse(noteAttributes: " dynamics=\"\(dynamics)\""))?.notes.first?.pitch == 60)
    }

    @Test(arguments: [("0", ["a"]), ("-1000", ["a"]), ("2", ["", "a"]), ("2000000000", [])])
    func readsLyricsWithAnOddVerse(number: String, expected: [String]) throws {
        let score = try parse(note: """
        <pitch><step>C</step><octave>4</octave></pitch><duration>1</duration><type>quarter</type>
        <lyric number="\(number)"><text>a</text></lyric>
        """)
        #expect(firstChord(score)?.lyrics.map(\.text) == expected)
    }

    @Test func readsANoteWithTooManyDots() throws {
        let dots = String(repeating: "<dot/>", count: 100)
        let score = try parse(note: """
        <pitch><step>C</step><octave>4</octave></pitch><duration>1</duration><type>quarter</type>\(dots)
        """)
        #expect(firstChord(score) != nil)
    }

    @Test(arguments: [201, 2000, 100_000])
    func refusesDeepNesting(depth: Int) {
        let xml = String(repeating: "<a>", count: depth) + String(repeating: "</a>", count: depth)
        #expect(throws: SheetMusicError.self) { try XMLTreeParser.parse(Data(xml.utf8)) }
    }

    @Test func readsTheDeepestAllowedNesting() throws {
        let xml = String(repeating: "<a>", count: 200) + String(repeating: "</a>", count: 200)
        #expect(try XMLTreeParser.parse(Data(xml.utf8)).name == "a")
    }
}

struct DamagedMSCXTests {
    private func parse(division: String = "480", voice: String) throws -> Score {
        try MSCXParser.parse(Data("""
        <museScore version="4.60"><Score><Division>\(division)</Division>
        <Part id="1"><Staff id="1"/><trackName>A</trackName><Instrument id="piano"/></Part>
        <Staff id="1"><Measure><voice>\(voice)</voice></Measure></Staff></Score></museScore>
        """.utf8))
    }

    private func chord(_ extra: String = "", pitch: String = "60", tpc: String = "14") -> String {
        "<Chord>\(extra)<durationType>quarter</durationType>"
            + "<Note><pitch>\(pitch)</pitch><tpc>\(tpc)</tpc></Note></Chord>"
    }

    @Test func readsAnOrdinaryChord() throws {
        #expect(try parse(voice: chord()).parts.count == 1)
    }

    @Test func refusesImpossibleNumbers() {
        let voices = [
            chord("<dots>-1</dots>"),
            chord("<dots>1000</dots>"),
            chord(pitch: "2000000000"),
            chord(tpc: "9223372036854775807"),
            "<TimeSig><sigN>4</sigN><sigD>0</sigD></TimeSig>" + chord(),
        ]
        for voice in voices {
            #expect(throws: SheetMusicError.self) { try parse(voice: voice) }
        }
        #expect(throws: SheetMusicError.self) { try parse(division: "9223372036854775807", voice: chord()) }
    }

    @Test func dropsAnImpossibleVerse() throws {
        let score = try parse(voice: chord("<Lyrics><no>2000000000</no><text>a</text></Lyrics>"))
        #expect(score.parts.count == 1)
    }

    @Test func refusesDeeplyNestedTuplets() {
        let tuplet = "<Tuplet><normalNotes>2</normalNotes><actualNotes>3</actualNotes></Tuplet>"
        #expect(throws: SheetMusicError.self) {
            try parse(voice: String(repeating: tuplet, count: 60) + chord())
        }
    }
}
