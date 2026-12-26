import Foundation
import SheetMusicCore
import SheetMusicMIDI
import SheetMusicMusicXML
import Testing

/// `MusicXMLParser.transpositions` reports `<transpose>` beside the score and leaves the score as it was.
@Suite("Transpositions in MusicXML")
struct MusicXMLTranspositionTests {
    @Test("semitones from written to sounding pitch, one per part", arguments: [
        ("", 0),
        ("<transpose><diatonic>-1</diatonic><chromatic>-2</chromatic></transpose>", -2),
        ("<transpose><chromatic>-9</chromatic><octave-change>-1</octave-change></transpose>", -21),
        ("<transpose><chromatic>0</chromatic><double/></transpose>", -12),
        ("<transpose><chromatic>0</chromatic><double above=\"yes\"/></transpose>", 12),
        ("<transpose><chromatic>x</chromatic></transpose>", 0),
        ("<transpose><chromatic>9223372036854775807</chromatic></transpose>", 0),
    ])
    func semitones(transpose: String, expected: Int) throws {
        #expect(try MusicXMLParser.transpositions(Self.score([transpose, ""])) == [expected, 0])
        #expect(try MusicXMLParser.transpositions(Self.score(["", transpose])) == [0, expected])
    }

    @Test("the first transposition of a part counts, wherever it stands")
    func firstTransposition() throws {
        let measures = """
        <measure number="1"><attributes><divisions>1</divisions></attributes></measure>
        <measure number="2"><attributes><transpose><chromatic>-2</chromatic></transpose></attributes></measure>
        <measure number="3"><attributes><transpose><chromatic>3</chromatic></transpose></attributes></measure>
        """
        let data = Data("<score-partwise><part id=\"P1\">\(measures)</part></score-partwise>".utf8)
        #expect(try MusicXMLParser.transpositions(data) == [-2])
    }

    @Test("the score keeps its written pitches and is the same as without the transposition")
    func scoreIsUnchanged() throws {
        let transpose = "<transpose><chromatic>-2</chromatic></transpose>"
        let plain = try MusicXMLParser.parse(Self.score([""]))
        let transposing = try MusicXMLParser.parse(Self.score([transpose]))
        #expect(transposing.parts[0].instrument == plain.parts[0].instrument)
        #expect(try MidiRenderer.render(score: transposing) == MidiRenderer.render(score: plain))
        #expect(transposing.parts[0].instrument.transposeChromatic == 0)
    }

    private static func score(_ transposes: [String]) -> Data {
        let list = transposes.indices.map {
            "<score-part id=\"P\($0)\"><part-name>Part \($0)</part-name></score-part>"
        }
        let parts = transposes.indices.map { index in
            """
            <part id="P\(index)"><measure number="1">
            <attributes><divisions>1</divisions>\(transposes[index])</attributes>
            <note><pitch><step>D</step><octave>5</octave></pitch><duration>4</duration><type>whole</type></note>
            </measure></part>
            """
        }
        return Data("""
        <score-partwise version="4.0"><part-list>\(list.joined())</part-list>\(parts.joined())</score-partwise>
        """.utf8)
    }
}
