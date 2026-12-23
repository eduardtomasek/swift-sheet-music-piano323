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
}
