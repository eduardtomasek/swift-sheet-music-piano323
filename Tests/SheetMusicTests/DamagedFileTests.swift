import Foundation
@testable import SheetMusicCore
@testable import SheetMusicMSCX
@testable import SheetMusicMusicXML
@testable import SheetMusicXMLTools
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
        #expect(!fault.message.contains("9223"))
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

    @Test func keepsAGoodVerseBesideOneNumberedZero() throws {
        let score = try parse(note: """
        <pitch><step>C</step><octave>4</octave></pitch><duration>1</duration><type>quarter</type>
        <lyric number="1"><text>a</text></lyric><lyric number="0"><text>b</text></lyric>
        """)
        #expect(firstChord(score)?.lyrics.map(\.text) == ["a", "b"])
    }

    @Test(arguments: ["root-alter", "bass-alter"], ["1e30", "nan", "-10"])
    func readsTheNotesUnderAnImpossibleChordSymbol(element: String, alter: String) throws {
        let part = String(element.prefix(4))
        let root = part == "root" ? "" : "<root><root-step>C</root-step></root>"
        let score = try MusicXMLParser.parse(Data("""
        <score-partwise version="4.0"><part-list><score-part id="P1"><part-name>A</part-name></score-part></part-list>
        <part id="P1"><measure number="1"><attributes><divisions>1</divisions></attributes>
        <harmony>\(root)<\(part)><\(part)-step>C</\(part)-step><\(element)>\(alter)</\(element)></\(part)>
        <kind>major</kind></harmony>
        <note><pitch><step>C</step><octave>4</octave></pitch><duration>1</duration><type>quarter</type></note>
        </measure></part></score-partwise>
        """.utf8))
        #expect(firstChord(score) != nil)
    }

    /// Each value is within its range, only their sum has no exact fraction an `Int` could hold.
    @Test func addsDurationsWithoutACommonDivisor() throws {
        let notes = [999_983, 999_979, 999_961, 999_959].map { divisions in
            "<attributes><divisions>\(divisions)</divisions></attributes>"
                + "<note><pitch><step>C</step><octave>4</octave></pitch><duration>1</duration></note>"
        }
        let score = try MusicXMLParser.parse(Data("""
        <score-partwise version="4.0"><part-list><score-part id="P1"><part-name>A</part-name></score-part></part-list>
        <part id="P1"><measure number="1">\(notes.joined())</measure></part></score-partwise>
        """.utf8))
        #expect(firstChord(score) != nil)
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
        try MSCXParser.parse(Data(document(division: division, voice: voice).utf8))
    }

    private func document(division: String = "480", voice: String) -> String {
        """
        <museScore version="4.60"><Score><Division>\(division)</Division>
        <Part id="1"><Staff id="1"/><trackName>A</trackName><Instrument id="piano"/></Part>
        <Staff id="1"><Measure><voice>\(voice)</voice></Measure></Staff></Score></museScore>
        """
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

    @Test(arguments: [
        ("no", "<Chord><Lyrics><no>2000000000</no><text>a</text></Lyrics><durationType>quarter</durationType>"
            + "<Note><pitch>60</pitch><tpc>14</tpc></Note></Chord>"),
        ("base", "<Harmony><root>14</root><base>9223372036854775807</base></Harmony>"),
        ("frets", "<FretDiagram><frets>0</frets></FretDiagram>"),
    ])
    func dropsAndReportsAnImpossibleNumber(element: String, xml: String) throws {
        let result = try MSCXParser.parseWithDiagnostics(Data(document(voice: xml + chord()).utf8))
        #expect(result.score.parts.count == 1)
        #expect(result.diagnostics.contains { $0.code == "mscx.number.outOfRange" && $0.location == element })
    }

    @Test(arguments: ["-9223372036854775808/1", "1/9223372036854775807", "9223372036854775807/3"])
    func readsImpossibleFractions(fraction: String) throws {
        let voice = "<Rest><durationType>measure</durationType><duration>\(fraction)</duration></Rest>"
            + "<location><fractions>\(fraction)</fractions></location>" + chord()
        #expect(try parse(voice: voice).parts.count == 1)
    }

    @Test func readsAChordOnANegativeTrack() throws {
        let xml = document(voice: chord("<track>-1</track>"))
            .replacing("<voice>", with: "").replacing("</voice>", with: "")
        #expect(try MSCXParser.parse(Data(xml.utf8)).parts.count == 1)
    }

    @Test func refusesDeeplyNestedTuplets() {
        let tuplet = "<Tuplet><normalNotes>2</normalNotes><actualNotes>3</actualNotes></Tuplet>"
        #expect(throws: SheetMusicError.self) {
            try parse(voice: String(repeating: tuplet, count: 60) + chord())
        }
    }
}

struct FractionLimitTests {
    @Test func keepsOrdinaryFractionsExact() {
        #expect(Fraction(numerator: 6, denominator: 8) == Fraction(numerator: 3, denominator: 4))
        #expect(Fraction(numerator: 1 << 30, denominator: 3).numerator == 1 << 30)
        #expect(Fraction(numerator: 0, denominator: 7).denominator == 1)
    }

    @Test func approximatesFractionsPastTheLimit() {
        let nearThird = Fraction(numerator: 1 << 40, denominator: 3 * (1 << 40) + 1)
        #expect(abs(Double(nearThird.numerator) / Double(nearThird.denominator) - 1.0 / 3) < 0.000_001)
        #expect(Fraction(numerator: .min, denominator: 1).numerator == -(1 << 30))
        #expect(Fraction(numerator: 1, denominator: .max).numerator == 0)
    }

    @Test func calculatesAtTheLimit() {
        let large = Fraction(numerator: .max, denominator: 1)
        let small = Fraction(numerator: 1, denominator: (1 << 30) - 1)
        #expect((large + large).numerator == 1 << 30)
        #expect((large - small + small).numerator > 0)
        #expect(large.ticks(division: 480) > 0)
    }
}
