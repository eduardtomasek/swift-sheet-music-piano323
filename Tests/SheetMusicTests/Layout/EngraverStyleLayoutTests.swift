import Foundation
import SheetMusicCore
import SheetMusicFoundation
@testable import SheetMusicLayout
import SheetMusicMusicXML
import Testing

/// What `EngraverStyle.abcjs` does to whole lines of music, on the examples the README's pictures are drawn from
/// (`docs/fork/examples`). Each test also lays the example out in MuseScore's style, where the same measurement must
/// come out the other way: an example that stopped showing the difference would prove nothing.
@Suite("Engraver style, whole lines")
struct EngraverStyleLayoutTests {
    private let _installFontMetrics = TestSupport.installFontMetrics

    // MARK: - Reading a layout

    /// An element in system coordinates.
    private struct Placed {
        let element: LayoutElement
        let dx: CGFloat
    }

    private static let sp: CGFloat = 8
    /// Set on a text, it keeps the two styles from differing in the face too.
    private static let oneFace = TextProperties(face: "Edwin", size: 10, style: [])

    /// The example's score, with `replacing` applied to its MusicXML first.
    private static func score(_ example: String, replacing: [(String, String)] = []) throws -> Score {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../../docs/fork/examples/\(example).musicxml").standardized
        var xml = try String(contentsOf: url, encoding: .utf8)
        for (old, new) in replacing {
            try #require(xml.contains(old))
            xml = xml.replacingOccurrences(of: old, with: new)
        }
        return try MusicXMLParser.parse(Data(xml.utf8))
    }

    private static func editStaff(of score: inout Score, _ edit: (inout Staff) -> Void) {
        score.parts.updateValue(at: 0) { part in part.staves.updateValue(at: 0) { edit(&$0) } }
    }

    private static func systems(_ score: Score, _ engraver: EngraverStyle, width: CGFloat = 560) -> [LayoutSystem] {
        LayoutEngine.layout(
            score: score,
            options: ScoreViewOptions(
                staffSize: sp * 4, includeTitleFrame: false, measureNumbers: .hidden, engraver: engraver,
            ),
            availableWidth: width,
        ).systems
    }

    private static func placed(_ system: LayoutSystem) -> [Placed] {
        system.measures.flatMap { measure in measure.elements.map { Placed(element: $0, dx: measure.origin.x) } }
    }

    private static func fingerings(_ system: LayoutSystem) -> [CGPoint] {
        placed(system).compactMap {
            guard case let .staffText(_, origin, _, .fingering, _, _, _, _, _) = $0.element else { return nil }
            return CGPoint(x: $0.dx + origin.x, y: origin.y)
        }
    }

    /// Every notehead with its chord's voice and stem.
    private static func heads(_ system: LayoutSystem) -> [(voice: Int, stemUp: Bool, at: CGPoint)] {
        placed(system).flatMap { item -> [(voice: Int, stemUp: Bool, at: CGPoint)] in
            guard case let .chord(notes, _, stem, _, _, _, _, voice, _, _, _) = item.element else { return [] }
            return notes.map { (voice, stem == .up, CGPoint(x: item.dx + $0.origin.x, y: $0.origin.y)) }
        }
    }

    private static func syllables(_ system: LayoutSystem) -> [(text: String, center: CGPoint, width: CGFloat)] {
        placed(system).compactMap { item in
            guard case let .textMark(.lyrics(_, _, _, _, properties), text, origin, rich) = item.element
            else { return nil }
            let width = LayoutEngine.lyricsTextWidth(
                text, properties: properties, rich: rich, metrics: StaffMetrics(staffSize: sp * 4),
            )
            return (text, CGPoint(x: item.dx + origin.x, y: origin.y), width)
        }
    }

    private static func pedals(
        _ system: LayoutSystem,
    ) -> [(from: CGPoint, to: CGPoint, fromBefore: Bool, goesOn: Bool)] {
        (system.spanners + system.measures.flatMap(\.elements)).compactMap {
            guard case let .spannerSegment(.pedal, from, to, left, right, _, _, _, _) = $0 else { return nil }
            return (from, to, left, right)
        }.sorted { $0.from.x < $1.from.x }
    }

    private static func spread(_ values: [CGFloat]) -> CGFloat {
        (values.max() ?? 0) - (values.min() ?? 0)
    }

    // MARK: - Fingerings

    @Test("fingerings stand in one row, clear of the stems")
    func fingeringsInOneRow() throws {
        let score = try Self.score("fingerings-in-a-row")
        func measured(_ engraver: EngraverStyle) throws -> (spread: CGFloat, crossedStems: Int) {
            let system = try #require(Self.systems(score, engraver).first)
            let digits = Self.fingerings(system)
            try #require(digits.count == 8)
            // The origin is the digit's bottom edge; a quarter's stem ends 3.5 sp above its note.
            let crossed = Self.heads(system).filter { head in
                let tip = head.at.y - Self.sp * 3.5
                return head.stemUp && digits.contains { abs($0.x - head.at.x) < Self.sp * 2 && $0.y > tip }
            }
            return (Self.spread(digits.map(\.y)), crossed.count)
        }
        let abcjs = try measured(.abcjs)
        #expect(abcjs.spread < 0.001)
        #expect(abcjs.crossedStems == 0)
        let museScore = try measured(.museScore)
        #expect(museScore.spread > 1)
        #expect(museScore.crossedStems > 0)
    }

    @Test("two voices get a row above the staff and a row below it")
    func fingeringRowPerSide() throws {
        var score = try Self.score("rests-between-voices")
        Self.editStaff(of: &score) { staff in
            for m in staff.measures.indices { for v in staff.measures[m].voices.indices {
                for e in staff.measures[m].voices[v].elements.indices {
                    staff.measures[m].voices[v].elements.updateValue(at: e) { element in
                        guard case var .chord(chord) = element, !chord.notes.isEmpty else { return }
                        chord.notes.updateNote(at: 0) { $0.fingerings = [Fingering(text: "\(v + 1)")] }
                        element = .chord(chord)
                    }
                }
            } }
        }
        let system = try #require(Self.systems(score, .abcjs).first)
        let digits = Self.fingerings(system)
        let heads = Self.heads(system)
        try #require(digits.count == heads.count)
        let highest = try #require(heads.map(\.at.y).min()), lowest = try #require(heads.map(\.at.y).max())
        let above = digits.filter { $0.y < highest }, below = digits.filter { $0.y > lowest }
        #expect(above.count == heads.count { $0.voice == 0 })
        #expect(below.count == heads.count { $0.voice == 1 })
        #expect(Self.spread(above.map(\.y)) < 0.001)
        #expect(Self.spread(below.map(\.y)) < 0.001)
    }

    @Test("a fermata stands over the fingering of its note")
    func fermataOverFingering() throws {
        let five = "<technical><fingering>5</fingering></technical>"
        let score = try Self.score("fingerings-in-a-row", replacing: [(five, five + "<fermata/>")])
        let system = try #require(Self.systems(score, .abcjs).first)
        let fermatas = Self.placed(system).compactMap { item -> CGPoint? in
            guard case let .fermata(_, origin, _) = item.element else { return nil }
            return CGPoint(x: item.dx + origin.x, y: origin.y)
        }
        #expect(fermatas.count == 2)
        for fermata in fermatas {
            let digit = try #require(Self.fingerings(system).first { abs($0.x - fermata.x) < Self.sp * 2 })
            // The digit is 1.4 sp tall, and the fermata reaches 1 sp below its center.
            #expect(fermata.y <= digit.y - Self.sp * 2.4)
        }
    }

    // MARK: - Pedal

    @Test("a pedal line runs under the lyrics and unbroken over a bar line")
    func pedalUnderLyrics() throws {
        let score = try Self.score("pedal-line")
        func measured(_ engraver: EngraverStyle) throws -> (isUnderLyrics: Bool, gaps: [CGFloat]) {
            let system = try #require(Self.systems(score, engraver).first)
            let lines = Self.pedals(system)
            try #require(lines.count == 3)
            let words = try #require(Self.syllables(system).map(\.center.y).max())
            return (lines.allSatisfy { $0.from.y > words }, zip(lines, lines.dropFirst()).map { $1.from.x - $0.to.x })
        }
        let abcjs = try measured(.abcjs)
        #expect(abcjs.isUnderLyrics)
        #expect(abcjs.gaps.allSatisfy { abs($0) < 0.001 }, "\(abcjs.gaps)")
        let museScore = try measured(.museScore)
        #expect(!museScore.isUnderLyrics)
        #expect(museScore.gaps.allSatisfy { $0 > Self.sp })
    }

    @Test("a pedal line cut by a line break runs to the edge of its last bar")
    func pedalOverLineBreak() throws {
        let score = try Self.score("pedal-line")
        let systems = Self.systems(score, .abcjs, width: 300)
        try #require(systems.count > 1)
        let line = try #require(Self.pedals(systems[0]).last), bar = try #require(systems[0].measures.last)
        #expect(line.goesOn)
        #expect(abs(line.to.x - (bar.origin.x + bar.width)) < 0.001)
        let rest = try #require(Self.pedals(systems[1]).first), firstBar = try #require(systems[1].measures.first)
        #expect(rest.fromBefore)
        #expect(abs(rest.from.x - firstBar.origin.x) < 0.001)
        let firstHead = try #require(Self.heads(systems[1]).map(\.at.x).min())
        #expect(abs(rest.to.x - firstHead) < Self.sp)
    }

    // MARK: - Chord symbols

    @Test("chord symbols stand in one row")
    func chordSymbolsInOneRow() throws {
        var score = try Self.score("chord-symbols")
        // The same symbol in the same face over every note: only the height is under test.
        Self.editStaff(of: &score) { staff in
            for m in staff.measures.indices {
                let voice = staff.measures[m].voices[0]
                let elements = voice.elements.flatMap { element -> [VoiceElement] in
                    guard case .chord = element else { return [element] }
                    return [.harmony(Harmony(name: "C", play: false, properties: Self.oneFace)), element]
                }
                staff.measures[m].voices[0] = Voice(elements: elements, tuplets: voice.tuplets)
            }
        }
        func heights(_ engraver: EngraverStyle) throws -> [CGFloat] {
            let system = try #require(Self.systems(score, engraver).first)
            return Self.placed(system).compactMap {
                if case let .harmony(harmony) = $0.element { CGFloat(harmony.y) } else { nil }
            }
        }
        let abcjs = try heights(.abcjs), museScore = try heights(.museScore)
        #expect(abcjs.count == 5)
        #expect(Self.spread(abcjs) < 0.001)
        #expect(Self.spread(museScore) > 1)
        // As high as the highest one needs, no higher.
        #expect(try abs(#require(abcjs.first) - #require(museScore.min())) < 0.001)
    }

    // MARK: - Text faces and "rit."

    @Test("texts take abcjs's faces, unless they name their own")
    func textFaces() throws {
        func faces(_ score: Score, _ engraver: EngraverStyle) throws -> [String: String] {
            var result: [String: String] = [:]
            for item in try Self.placed(#require(Self.systems(score, engraver).first)) {
                switch item.element {
                case let .staffText(_, _, _, .fingering, _, _, properties, _, _):
                    result["finger"] = properties.face ?? "default"
                case let .rehearsalMark(_, _, _, _, _, _, properties, _):
                    result["mark"] = properties.face ?? "default"
                default: break
                }
            }
            return result
        }
        var score = try Self.score("text-like-the-website")
        #expect(try faces(score, .abcjs) == ["finger": "Helvetica", "mark": "Times New Roman"])
        #expect(try faces(score, .museScore) == ["finger": "default", "mark": "default"])
        for m in score.systemMeasures.indices {
            score.systemMeasures.updateValue(at: m) { measure in
                for e in measure.elements.indices {
                    measure.elements.updateValue(at: e) {
                        guard case var .rehearsalMark(mark) = $0.element else { return }
                        mark.properties.face = "Georgia"
                        $0.element = .rehearsalMark(mark)
                    }
                }
            }
        }
        #expect(try faces(score, .abcjs)["mark"] == "Georgia")
    }

    @Test("rit. is a word without a line")
    func ritardando() throws {
        let score = try Self.score("text-like-the-website")
        func lines(_ engraver: EngraverStyle, width: CGFloat) -> [(length: CGFloat, hasText: Bool)] {
            Self.systems(score, engraver, width: width).flatMap { system in
                (Self.placed(system).map(\.element) + system.spanners).compactMap { element in
                    guard case let .spannerSegment(.gradualTempoChange, from, to, _, _, _, _, rich, _) = element
                    else { return nil }
                    return (to.x - from.x, rich != nil)
                }
            }
        }
        // Wide: one line of music. Narrow: the tempo line would go on over a line break.
        for width in [900.0, 260.0] {
            let abcjs = lines(.abcjs, width: width)
            #expect(abcjs.count == 1)
            #expect(abcjs.first?.length == 0)
            #expect(abcjs.first?.hasText == true)
        }
        #expect(try #require(lines(.museScore, width: 900).first).length > 50)
        #expect(lines(.museScore, width: 260).count > 1)
    }

    // MARK: - Lyrics at the brace

    /// The example's last line, which starts with a long word: how far right of the staff's edge that word starts, and
    /// how far before the next one it ends.
    private static func longWord(_ score: Score, _ engraver: EngraverStyle) throws -> (left: CGFloat, room: CGFloat) {
        let system = try #require(systems(score, engraver).last)
        let words = syllables(system).sorted { $0.center.x < $1.center.x }
        try #require(words.count > 1 && words[0].text == "strengthened")
        let left = try words[0].center.x - words[0].width / 2 - #require(system.measures.first).origin.x
        return (left, words[1].center.x - words[1].width / 2 - words[0].center.x - words[0].width / 2)
    }

    @Test("a long first word moves off the brace, to the staff's edge")
    func longWordOffTheBrace() throws {
        let by = "<lyric number=\"1\"><syllabic>single</syllabic><text>by</text></lyric>"
        let score = try Self.score("lyrics-at-the-brace", replacing: [(by, "")])
        #expect(try abs(Self.longWord(score, .abcjs).left - Self.sp * 0.3) < 0.001)
        #expect(try Self.longWord(score, .museScore).left < -Self.sp)
    }

    @Test("a long first word moves only as far as the next word leaves room")
    func longWordKeepsOffTheNext() throws {
        // Set large, the word has more to move than the next one leaves it.
        let large = TextProperties(face: "Edwin", size: 12, style: [.bold])
        var score = try Self.score("lyrics-at-the-brace")
        Self.editStaff(of: &score) { staff in
            for m in staff.measures.indices {
                for e in staff.measures[m].voices[0].elements.indices {
                    guard case var .chord(chord) = staff.measures[m].voices[0].elements[e] else { continue }
                    for l in chord.lyrics.indices { chord.lyrics[l].properties = large }
                    staff.measures[m].voices[0].elements.updateValue(at: e) { $0 = .chord(chord) }
                }
            }
        }
        let abcjs = try Self.longWord(score, .abcjs), museScore = try Self.longWord(score, .museScore)
        #expect(abs(abcjs.room - Self.sp * 0.6) < 0.001)
        #expect(abcjs.left > museScore.left + Self.sp)
    }

    @Test("no hyphen sticks to a line's first syllable")
    func noLeadingHyphen() throws {
        let score = try Self.score("lyrics-at-the-brace")
        func leadingHyphens(_ engraver: EngraverStyle) throws -> Int {
            try Self.systems(score, engraver).reduce(0) { sum, system in
                let first = try #require(Self.syllables(system).map(\.center.x).min())
                return sum + Self.placed(system).count {
                    if case let .lyricHyphen(from, _, _) = $0.element { $0.dx + from.x < first } else { false }
                }
            }
        }
        #expect(try leadingHyphens(.abcjs) == 0)
        #expect(try leadingHyphens(.museScore) == 1)
    }

    @Test("a held syllable's line starts after the syllable where it was moved to")
    func melismaFollowsMovedSyllable() throws {
        // "strengthened" is held over the next two notes.
        // Set large, the word has more to move than the next one leaves it.
        let large = TextProperties(face: "Edwin", size: 12, style: [.bold])
        var score = try Self.score("lyrics-at-the-brace")
        let ticks = score.division * 3 / 2
        Self.editStaff(of: &score) { staff in
            var passed = 0
            for e in staff.measures[2].voices[0].elements.indices {
                staff.measures[2].voices[0].elements.updateValue(at: e) { element in
                    guard case var .chord(chord) = element, !chord.lyrics.isEmpty else { return }
                    if passed == 0 { chord.lyrics[0].ticks = ticks }
                    if passed == 1 || passed == 2 { chord.lyrics = [] }
                    passed += 1
                    element = .chord(chord)
                }
            }
        }
        func measured(_ engraver: EngraverStyle) throws -> (left: CGFloat, gap: CGFloat) {
            let system = try #require(Self.systems(score, engraver).last)
            let word = try #require(Self.syllables(system).first { $0.text == "strengthened" })
            let line = try #require(Self.placed(system).compactMap { item -> CGFloat? in
                if case let .lyricsMelisma(from, _, _) = item.element { item.dx + from.x } else { nil }
            }.first)
            return (word.center.x - word.width / 2, line - (word.center.x + word.width / 2))
        }
        let abcjs = try measured(.abcjs), museScore = try measured(.museScore)
        #expect(abcjs.left > museScore.left + 1)
        #expect(abs(abcjs.gap - Self.sp * 0.25) < 0.001)
        #expect(abs(museScore.gap - Self.sp * 0.25) < 0.001)
    }

    // MARK: - Rests

    @Test("a rest stands clear of the other voice's notes, on its own voice's side", arguments: [0, 1])
    func restsClearOfOtherVoice(voice: Int) throws {
        // As written, the second voice's rests meet the first voice's notes. An octave up, the second voice's half
        // notes meet the first voice's rests.
        let low = "<octave>4</octave></pitch><duration>4</duration><voice>2</voice>"
        let score = try Self.score(
            "rests-between-voices",
            replacing: voice == 0 ? [(low, low.replacingOccurrences(of: "4</octave>", with: "5</octave>"))] : [],
        )
        func rests(_ engraver: EngraverStyle) throws -> [(y: CGFloat, distance: CGFloat)] {
            let system = try #require(Self.systems(score, engraver).first)
            let heads = Self.heads(system).filter { $0.voice != voice }
            return Self.placed(system).compactMap { item in
                guard case let .rest(_, origin, restVoice, _, _) = item.element, restVoice == voice else { return nil }
                let near = heads.filter { abs($0.at.x - item.dx - origin.x) < Self.sp * 1.6 }
                return (origin.y, near.map { abs($0.at.y - origin.y) }.min() ?? .infinity)
            }
        }
        let abcjs = try rests(.abcjs), museScore = try rests(.museScore)
        #expect(abcjs.count == 2)
        #expect(abcjs.allSatisfy { $0.distance >= Self.sp * 1.8 })
        #expect(museScore.contains { $0.distance < Self.sp * 1.8 })
        for (moved, original) in zip(abcjs, museScore) {
            #expect(voice == 0 ? moved.y <= original.y : moved.y >= original.y)
        }
    }
}
