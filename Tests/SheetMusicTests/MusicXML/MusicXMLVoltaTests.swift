import Foundation
@testable import SheetMusicCore
@testable import SheetMusicMSCX
@testable import SheetMusicMusicXML
import Testing

/// Repeat endings from `<barline><ending>`: on the first staff once, whatever part and however completely the file
/// writes them.
@Suite("MusicXML voltas")
struct MusicXMLVoltaTests {
    /// One bar's left and right `<ending>` elements.
    private typealias Bar = (left: String, right: String)

    private static let start1 = #"<ending number="1" type="start"/>"#
    private static let stop1 = #"<ending number="1" type="stop"/>"#
    private static let start2 = #"<ending number="2" type="start"/>"#
    private static let stop2 = #"<ending number="2" type="stop"/>"#

    private static func score(_ parts: [[Bar]]) throws -> Score {
        let time = "<time><beats>4</beats><beat-type>4</beat-type></time>"
        let list = parts.indices.map { "<score-part id=\"P\($0)\"><part-name>P</part-name></score-part>" }.joined()
        let bodies = parts.enumerated().map { index, bars in
            let measures = bars.enumerated().map { number, bar in
                let attributes = number == 0 ? "<attributes><divisions>1</divisions>\(time)</attributes>" : ""
                return """
                <measure number="\(number + 1)"><barline location="left">\(bar.left)</barline>\(attributes)
                <note><pitch><step>C</step><octave>5</octave></pitch><duration>4</duration><type>whole</type></note>
                <barline location="right">\(bar.right)</barline></measure>
                """
            }.joined()
            return "<part id=\"P\(index)\">\(measures)</part>"
        }.joined()
        let xml = "<score-partwise><part-list>\(list)</part-list>\(bodies)</score-partwise>"
        return try MusicXMLParser.parse(Data(xml.utf8))
    }

    /// Every volta side with its bar, in the order the staff holds them.
    private static func voltas(_ score: Score, part: Int = 0) -> [(measure: Int, spanner: Spanner)] {
        score.parts[part].staves[0].measures.enumerated().flatMap { index, measure in
            measure.voices.flatMap(\.elements).compactMap { element in
                guard case let .spanner(spanner) = element, spanner.kind == .volta else { return nil }
                return (index, spanner)
            }
        }
    }

    private static func begins(_ score: Score) -> [(measure: Int, spanner: Spanner)] {
        voltas(score).filter { !$0.spanner.isEndMarker }
    }

    @Test("a first and a second ending, each with its end marker before the next begin")
    func pair() throws {
        let score = try Self.score([[("", ""), (Self.start1, Self.stop1), (Self.start2, Self.stop2), ("", "")]])
        let voltas = Self.voltas(score)
        #expect(voltas.map(\.measure) == [1, 2, 2, 3])
        #expect(voltas.map(\.spanner.isEndMarker) == [false, true, false, true])
        let begins = Self.begins(score)
        #expect(begins.map(\.spanner.voltaEndings) == [[1], [2]])
        #expect(begins.map(\.spanner.nextMeasuresOffset) == [1, 1])
        #expect(begins.allSatisfy { $0.spanner.lineProperties?.endHook == .hook90 && $0.spanner.visible })
        #expect(begins.allSatisfy { $0.spanner.beginText == nil })
    }

    @Test("a bracket over more bars, and one that ends with the score")
    func lengths() throws {
        let score = try Self.score([[(Self.start1, ""), ("", Self.stop1), (Self.start2, ""), ("", Self.stop2)]])
        let begins = Self.begins(score)
        #expect(begins.map(\.measure) == [0, 2])
        #expect(begins[0].spanner.nextMeasuresOffset == 2)
        #expect(begins[0].spanner.nextFractionsOffset == nil)
        // The last bar has no next one: the end is its own far edge, as `SetVolta` writes it.
        #expect(begins[1].spanner.nextMeasuresOffset == 1)
        #expect(begins[1].spanner.nextFractionsOffset == Fraction(numerator: 1, denominator: 1))
        #expect(Self.voltas(score).last?.measure == 3)
    }

    @Test("every part repeats the endings, the first staff has them once")
    func parts() throws {
        let bars: [Bar] = [(Self.start1, Self.stop1), (Self.start2, Self.stop2), ("", "")]
        let score = try Self.score([bars, bars])
        #expect(Self.begins(score).count == 2)
        #expect(Self.voltas(score, part: 1).isEmpty)
    }

    @Test("endings only the second part writes go to the first staff")
    func secondPartOnly() throws {
        let score = try Self.score([[("", ""), ("", "")], [(Self.start1, Self.stop1), ("", "")]])
        #expect(Self.begins(score).map(\.spanner.voltaEndings) == [[1]])
        #expect(Self.voltas(score, part: 1).isEmpty)
    }

    @Test("several numbers, a printed text, no number, a hidden bracket and an open end")
    func variants() throws {
        let score = try Self.score([[
            (
                #"<ending number="1, 2,3" type="start">1.–3. &amp; x</ending>"#,
                #"<ending number="1, 2,3" type="stop"/>"#,
            ),
            (#"<ending number=" " type="start" print-object="no"/>"#, #"<ending number=" " type="discontinue"/>"#),
            ("", ""),
        ]])
        let begins = Self.begins(score).map(\.spanner)
        #expect(begins.map(\.voltaEndings) == [[1, 2, 3], []])
        #expect(begins.map(\.beginText) == ["1.–3. &amp; x", nil])
        #expect(begins.map(\.visible) == [true, false])
        #expect(begins.map { $0.lineProperties?.endHook } == [.hook90, nil])
    }

    @Test("a missing stop, a stop without a start and a stop on the next bar's left line")
    func incomplete() throws {
        let unclosed = try Self.score([[(Self.start1, ""), ("", ""), (Self.start2, ""), ("", "")]])
        #expect(Self.begins(unclosed).map(\.measure) == [0, 2])
        #expect(Self.begins(unclosed).map(\.spanner.nextMeasuresOffset) == [2, 1])
        #expect(try Self.voltas(Self.score([[("", Self.stop1), ("", "")]])).isEmpty)
        let late = try Self.score([[(Self.start1, ""), (Self.stop1, ""), ("", "")]])
        #expect(Self.begins(late).map(\.spanner.nextMeasuresOffset) == [1])
    }

    @Test("two starts in a bar make one bracket, and one past the first staff's end stops with it")
    func damaged() throws {
        let twice = try Self.score([[(Self.start1 + Self.start2, Self.stop2), (Self.start1, Self.stop1)]])
        #expect(Self.begins(twice).map(\.spanner.voltaEndings) == [[2], [1]])
        let inside = try Self.score([[(Self.start1 + Self.stop1 + Self.start2, Self.stop2), (Self.start2, Self.stop2)]])
        #expect(Self.begins(inside).map(\.measure) == [0, 1])
        let short = try Self.score([[("", ""), ("", "")], [("", ""), (Self.start1, ""), ("", Self.stop1)]])
        #expect(Self.begins(short).map(\.measure) == [1])
        #expect(Self.voltas(short).last?.measure == 1)
    }

    @Test("a triplet in a bar with a bracket keeps its notes")
    func tuplet() throws {
        let note = """
        <note><pitch><step>C</step><octave>5</octave></pitch><duration>2</duration><type>quarter</type>
        <time-modification><actual-notes>3</actual-notes><normal-notes>2</normal-notes></time-modification>
        """
        let bar = """
        \(note)<notations><tuplet type="start"/></notations></note>\(note)</note>
        \(note)<notations><tuplet type="stop"/></notations></note>
        <note><rest/><duration>6</duration><type>half</type></note>
        """
        let xml = """
        <score-partwise><part-list><score-part id="P1"><part-name>P</part-name></score-part></part-list><part id="P1">
        <measure number="1"><attributes><divisions>3</divisions></attributes><barline location="left">\(Self.start1)
        </barline>\(bar)<barline location="right">\(Self.stop1)</barline></measure>
        <measure number="2"><barline location="left">\(Self.start2)</barline>\(bar)</measure>
        </part></score-partwise>
        """
        let measures = try MusicXMLParser.parse(Data(xml.utf8)).parts[0].staves[0].measures
        for measure in measures {
            let voice = try #require(measure.voices.first)
            let tuplet = try #require(voice.tuplets.first)
            let first = tuplet.first.index(in: voice.elements)
            let last = tuplet.last.index(in: voice.elements)
            #expect(last - first == 2)
            let members = voice.elements.values[first ... last]
            #expect(members.allSatisfy { if case let .chord(chord) = $0 { !chord.notes.isEmpty } else { false } })
        }
        #expect(measures.count == 2)
    }

    @Test("the endings survive a save as MSCX")
    func mscxRoundTrip() throws {
        let score = try Self.score([[("", ""), (Self.start1, Self.stop1), (Self.start2, Self.stop2)]])
        let reread = try MSCXParser.parse(MSCXEncoder.encode(score))
        #expect(Self.voltas(reread).map(\.measure) == Self.voltas(score).map(\.measure))
        #expect(Self.begins(reread).map(\.spanner.voltaEndings) == [[1], [2]])
        #expect(Self.begins(reread).map(\.spanner.nextMeasuresOffset) == [1, 0])
    }
}
