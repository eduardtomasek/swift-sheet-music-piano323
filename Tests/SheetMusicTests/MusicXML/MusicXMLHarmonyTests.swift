import Foundation
@testable import SheetMusicCore
@testable import SheetMusicLayout
@testable import SheetMusicMusicXML
import Testing

/// `<harmony>`: what a chord symbol reads as, and which note it stands before.
struct MusicXMLHarmonyTests {
    private static let note = """
    <note><pitch><step>C</step><octave>5</octave></pitch><duration>2</duration><voice>1</voice>\
    <type>quarter</type></note>
    """

    private static func symbol(_ root: String, _ kind: String, _ rest: String = "") -> String {
        "<harmony><root>\(root)</root>\(kind)\(rest)</harmony>"
    }

    private static func step(_ step: String, _ alter: Int = 0, in name: String = "root") -> String {
        "<\(name)-step>\(step)</\(name)-step>" + (alter == 0 ? "" : "<\(name)-alter>\(alter)</\(name)-alter>")
    }

    private static func elements(_ body: String) throws -> [VoiceElement] {
        let xml = """
        <score-partwise><part-list><score-part id="P1"><part-name>P</part-name></score-part></part-list><part id="P1">
        <measure number="1"><attributes><divisions>2</divisions><time><beats>4</beats><beat-type>4</beat-type></time>
        </attributes>\(body)</measure></part></score-partwise>
        """
        let staff = try MusicXMLParser.parse(Data(xml.utf8)).parts[0].staves[0]
        return Array(staff.measures[0].voices[0].elements)
    }

    private static func name(_ harmony: String) throws -> String? {
        try elements(harmony + note).lazy.compactMap { element -> String? in
            guard case let .harmony(harmony) = element else { return nil }
            return HarmonyRendering.displayedName(for: harmony, style: .museScoreDefaults)
        }.first
    }

    @Test("kinds without a text of their own", arguments: [
        ("major", "C"), ("minor", "Cm"), ("dominant", "C7"), ("minor-seventh", "Cm7"), ("major-seventh", "Cmaj7"),
        ("suspended-second", "Csus2"), ("suspended-fourth", "Csus4"), ("half-diminished", "Cm7b5"),
        ("a kind of the future", "C"),
    ])
    func kinds(kind: String, expected: String) throws {
        #expect(try Self.name(Self.symbol(Self.step("C"), "<kind>\(kind)</kind>")) == expected)
    }

    @Test func theKindsOwnTextWins() throws {
        #expect(try Self.name(Self.symbol(Self.step("C"), "<kind text=\"M7\">major-seventh</kind>")) == "CM7")
        #expect(try Self.name("<harmony><kind text=\"tacet\">none</kind></harmony>") == "tacet")
        #expect(try Self.name("<harmony><kind>none</kind></harmony>") == "N.C.")
    }

    @Test func accidentalsDegreesAndBass() throws {
        #expect(try Self.name(Self.symbol(Self.step("E", -1), "<kind>major</kind>")) == "Eb")
        let bass = "<bass>\(Self.step("F", 1, in: "bass"))</bass>"
        #expect(try Self.name(Self.symbol(Self.step("D"), "<kind>major</kind>", bass)) == "D/F#")
        func degree(_ value: Int, _ alter: Int, _ type: String) -> String {
            "<degree><degree-value>\(value)</degree-value><degree-alter>\(alter)</degree-alter>"
                + "<degree-type>\(type)</degree-type></degree>"
        }
        #expect(try Self.name(Self.symbol(Self.step("G"), "<kind>major</kind>", degree(9, 0, "add"))) == "Gadd9")
        #expect(try Self.name(Self.symbol(Self.step("G"), "<kind>dominant</kind>", degree(5, -1, "alter"))) == "G7b5")
        let noThird = degree(3, 0, "subtract")
        #expect(try Self.name(Self.symbol(Self.step("G"), "<kind>dominant</kind>", noThird)) == "G7no3")
    }

    @Test func hiddenAndRootlessSymbolsAreSkipped() throws {
        let hidden = Self.symbol(Self.step("C"), "<kind>major</kind>")
            .replacingOccurrences(of: "<harmony>", with: "<harmony print-object=\"no\">")
        #expect(try Self.name(hidden) == nil)
        #expect(try Self.name("<harmony><function>IV</function><kind>major</kind></harmony>") == nil)
    }

    /// Each symbol goes before the note at its place: the clock, moved by `<offset>`.
    @Test func placeInTheMeasure() throws {
        let c = Self.symbol(Self.step("C"), "<kind>major</kind>")
        let g = Self.symbol(Self.step("G"), "<kind>major</kind>", "<offset>4</offset>")
        let kinds = try Self.elements(c + g + Self.note + Self.note + Self.note + Self.note).compactMap { element in
            switch element {
            case let .harmony(harmony): harmony.rootTpc == 14 ? "C" : "G"
            case .chord: "note"
            default: nil
            }
        }
        #expect(kinds == ["C", "note", "note", "G", "note", "note"])
    }
}
