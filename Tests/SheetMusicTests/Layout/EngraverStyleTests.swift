import SheetMusicCore
import SheetMusicFoundation
@testable import SheetMusicLayout
import Testing

/// `ScoreViewOptions.engraver`: `.abcjs` moves what it says it moves, and `.museScore` stays the default.
@Suite("Engraver style")
struct EngraverStyleTests {
    private let _installFontMetrics = TestSupport.installFontMetrics

    private static func metrics(_ engraver: EngraverStyle) -> StaffMetrics {
        LayoutEngine.layoutMetrics(for: ScoreViewOptions(staffSize: 40, engraver: engraver))
    }

    private static func layout(
        _ score: Score, _ engraver: EngraverStyle, cache: LayoutCache? = nil,
    ) -> LayoutDocument {
        LayoutEngine.layout(
            score: score, options: ScoreViewOptions(staffSize: 40, engraver: engraver), availableWidth: 700,
            cache: cache,
        )
    }

    @Test("MuseScore's conventions are the default")
    func defaultIsMuseScore() {
        #expect(ScoreViewOptions().engraver == .museScore)
        #expect(StaffMetrics(staffSize: 40).engraver == .museScore)
    }

    @Test("syllables stand further apart in abcjs style", arguments: [
        (EngraverStyle.museScore, 0.25, 0.5), (.abcjs, 0.6, 1.3),
    ])
    func syllableGaps(engraver: EngraverStyle, plain: CGFloat, dashed: CGFloat) {
        let metrics = Self.metrics(engraver)
        let next = [Lyric(text: "la")]
        let half = LayoutEngine.lyricsTextWidth("la", properties: TextProperties(), metrics: metrics) / 2
        for (syllabic, gap) in [(Syllabic.single, plain), (.begin, dashed)] {
            let width = LayoutEngine.lyricsPairWidth(
                currentLyrics: [Lyric(text: "la", syllabic: syllabic)], nextLyrics: next, metrics: metrics,
            )
            #expect(abs(width - (2 * half + metrics.sp * gap)) < 0.001)
        }
    }

    @Test("a blank rehearsal mark's caret stands where the typed mark is engraved", arguments: [
        EngraverStyle.museScore, .abcjs,
    ])
    func rehearsalMarkCaret(engraver: EngraverStyle) throws {
        var score = TextPlacementFixtures.score(role: .lyrics, text: "")
        var ids = EIDAllocator()
        score.assignMissingIDs(using: &ids)
        let anchor = VoiceElementID(
            staff: TextPlacementFixtures.address, measureIndex: 0, voiceIndex: 0, elementIndex: 0,
        )
        func caret(_ score: Score, at anchor: VoiceElementID, text: String) throws -> CGPoint {
            try #require(Self.layout(score, engraver).textEntryOrigin(
                kind: .rehearsalMark, at: anchor, text: text, placementStyle: score.style.textPlacement,
                elementProperties: .default, textProperties: TextProperties(),
            ))
        }
        let before = try caret(score, at: anchor, text: "")
        var typed = score
        _ = try TextInputPlanner.command(.rehearsalMark, at: anchor, text: "A").apply(to: &typed)
        let mapping = ScoreEditingAddressMap(score: score, hiddenStaves: [], previewScore: typed)
        let mapped = try #require(mapping.displayedItem(forFull: .text(.harmony(anchor: anchor)))?.textID?.anchor)
        #expect(try abs(before.x - caret(typed, at: mapped, text: "A").x) < 0.001)
    }

    @Test("a cache filled in one style is not served to the other")
    func cacheFollowsTheStyle() {
        let score = TextPlacementFixtures.score(role: .rehearsalMark, text: "A")
        func marks(_ document: LayoutDocument) -> [String] {
            document.systems.flatMap(\.measures).flatMap(\.elements).map { "\($0)" }
        }
        let cache = LayoutCache()
        let first = marks(Self.layout(score, .museScore, cache: cache))
        let second = marks(Self.layout(score, .abcjs, cache: cache))
        #expect(first != second)
        #expect(second == marks(Self.layout(score, .abcjs)))
    }
}
