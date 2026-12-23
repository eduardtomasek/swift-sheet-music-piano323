#if canImport(CoreGraphics)
    import CoreGraphics
#endif
import SheetMusicCore
import SheetMusicFoundation

// Rests in `EngraverStyle.abcjs`: clear of the other voices' notes.

extension LayoutEngine {
    /// Moves a rest away from the noteheads of the measure's other voices, a staff space at a time: up for the first
    /// and third voice, down for the second and fourth.
    static func clearRestsOfOtherVoices(in out: inout [LayoutElement], sp: CGFloat) {
        var heads: [(voice: Int, at: CGPoint)] = []
        for case let .chord(notes, _, _, _, _, _, _, voice, _, _, _) in out {
            heads += notes.map { (voice, $0.origin) }
        }
        for index in out.indices {
            guard case let .rest(duration, origin, voice, restID, hasLegerLine) = out[index] else { continue }
            let others = heads.filter { $0.voice != voice && abs($0.at.x - origin.x) < sp * 1.6 }
            guard !others.isEmpty else { continue }
            let step = voice.isMultiple(of: 2) ? -sp : sp
            var y = origin.y
            for _ in 0 ..< 10 where others.contains(where: { abs($0.at.y - y) < sp * 1.8 }) { y += step }
            guard y != origin.y else { continue }
            out[index] = .rest(
                duration: duration, origin: CGPoint(x: origin.x, y: y), voiceIndex: voice, restID: restID,
                hasLegerLine: hasLegerLine,
            )
        }
    }
}
