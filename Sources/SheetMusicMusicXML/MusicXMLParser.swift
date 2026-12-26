import SheetMusicCore
import SheetMusicFoundation
import SheetMusicXMLTools

/// Public façade that turns MusicXML bytes into a `Score`.
public enum MusicXMLParser {
    /// Parse uncompressed MusicXML bytes (`<score-partwise>` root) into a `Score`.
    public static func parse(_ data: Data) throws -> Score {
        try parse(data, options: .default)
    }

    /// Parse uncompressed MusicXML bytes with explicit import options.
    ///
    /// `<words>` and `<rehearsal>` keep their mixed content: the tree trims `text` once an element closes, but
    /// MuseScore keeps a text's trailing space (`testTempoTextSpace1_ref.mscx`), so the words are read from it.
    package static func parse(_ data: Data, options: MusicXMLImportOptions) throws -> Score {
        let parsed = try XMLTreeParser.parse(data, preservingMixedContentIn: mixedContentElements)
        // MusicXML has no diagnostics to report the dropped numbers through.
        let root = try XMLNumberLimits.musicXML.apply(to: parsed).root
        return try Score.decodeMusicXML(root, options: options)
    }

    /// The elements whose characters are read untrimmed, as MuseScore reads them.
    package static let mixedContentElements: Set = ["words", "rehearsal"]

    /// Parse a `.mxl` (zipped MusicXML) archive. Resolves the rootfile from
    /// `META-INF/container.xml` and delegates to `parse(_:)`.
    public static func parse(mxlData: Data) throws -> Score {
        let xmlBytes = try MXLReader.extractRootScore(mxlData: mxlData)
        return try parse(xmlBytes)
    }

    /// Semitones from written to sounding pitch for every `<part>`, in the order of `Score.parts`: a clarinet in B♭
    /// gives -2, a part without `<transpose>` gives 0. The first `<transpose>` of a part counts, later ones do not.
    ///
    /// `parse(_:)` ignores `<transpose>` and keeps the written pitches. It leaves `Instrument.transposeChromatic` at 0
    /// too: the model reads that as "the pitches are sounding ones", so layout and export would shift them.
    public static func transpositions(_ data: Data) throws -> [Int] {
        try XMLTreeParser.parse(data).all("part").map { part in
            let transpose = part.all("measure").lazy.flatMap { $0.all("attributes") }
                .compactMap { $0.first("transpose") }.first
            return transpose.map(semitones) ?? 0
        }
    }

    /// `transpositions(_:)` for a `.mxl` archive.
    public static func transpositions(mxlData: Data) throws -> [Int] {
        try transpositions(MXLReader.extractRootScore(mxlData: mxlData))
    }

    /// `<chromatic>` leaves whole octaves to `<octave-change>`, and `<double>` adds one more, down unless `above`.
    private static func semitones(_ transpose: XMLTreeNode) -> Int {
        // A damaged number must not overflow; past the MIDI range nothing sounds anyway.
        func number(_ name: String) -> Int {
            guard let value = Int(transpose.first(name)?.text ?? ""), (-127 ... 127).contains(value) else { return 0 }
            return value
        }
        let double = transpose.first("double").map { $0.attributes["above"] == "yes" ? 12 : -12 } ?? 0
        return number("chromatic") + 12 * number("octave-change") + double
    }

    // NOTE: `parse(contentsOf: URL)` is out of scope for this library release;
    // it will be added alongside the other URL-based API overloads in a later spec.
}
