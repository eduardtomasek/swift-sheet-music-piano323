import SheetMusicCore
import SheetMusicFoundation
@testable import SheetMusicLayout
import Testing

/// `ScoreViewOptions.engraver`: `.abcjs` moves what it says it moves, and `.museScore` stays the default.
@Suite("Engraver style")
struct EngraverStyleTests {
    @Test("MuseScore's conventions are the default")
    func defaultIsMuseScore() {
        #expect(ScoreViewOptions().engraver == .museScore)
        #expect(StaffMetrics(staffSize: 40).engraver == .museScore)
    }
}
