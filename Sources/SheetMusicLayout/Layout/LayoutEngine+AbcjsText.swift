#if canImport(CoreGraphics)
    import CoreGraphics
#endif
import SheetMusicCore
import SheetMusicFoundation

// Text in `EngraverStyle.abcjs`: the faces and sizes of abcjs's default format, which every Apple system carries, and
// "rit." as plain words.

extension LayoutEngine {
    private static let sans = "Helvetica"
    private static let serif = "Times New Roman"

    /// The words over the staff ("rit.").
    static let abcjsWords = TextProperties(face: sans, size: 10, style: [])

    /// abcjs has no tempo line: "rit." stands where the slowing starts and nothing runs on from it.
    static func isAbcjsWords(_ kind: LayoutElement.SpannerKind, metrics: StaffMetrics) -> Bool {
        metrics.engraver == .abcjs && kind == .gradualTempoChange
    }

    /// `score` with abcjs's faces on the texts that name none of their own. An element that sets a face, a size or a
    /// style keeps that one.
    static func settingAbcjsText(in score: Score) -> Score {
        var score = score
        for part in score.parts.indices {
            score.parts.updateValue(at: part) { part in
                for staff in part.staves.indices {
                    part.staves.updateValue(at: staff) { staff in
                        for measure in staff.measures.indices {
                            for voice in staff.measures[measure].voices.indices {
                                setAbcjsText(in: &staff.measures[measure].voices[voice])
                            }
                        }
                    }
                }
            }
        }
        for measure in score.systemMeasures.indices {
            score.systemMeasures.updateValue(at: measure) { measure in
                for index in measure.elements.indices {
                    measure.elements.updateValue(at: index) { placed in
                        switch placed.element {
                        case var .rehearsalMark(mark):
                            mark.properties.fill(face: serif, size: 12, style: [])
                            placed.element = .rehearsalMark(mark)
                        case var .tempo(tempo):
                            tempo.properties.fill(face: serif, size: 12, style: [.bold])
                            placed.element = .tempo(tempo)
                        case var .staffText(text):
                            text.properties.fill(face: sans, size: 10, style: [])
                            placed.element = .staffText(text)
                        default:
                            break
                        }
                    }
                }
            }
        }
        return score
    }

    private static func setAbcjsText(in voice: inout Voice) {
        for index in voice.elements.indices {
            switch voice.elements[index] {
            case var .harmony(harmony):
                harmony.properties.fill(face: sans, size: 10, style: [])
                voice.elements.updateValue(at: index) { $0 = .harmony(harmony) }
            case var .chord(chord):
                for note in chord.notes.indices where !chord.notes[note].fingerings.isEmpty {
                    chord.notes.updateNote(at: note) { note in
                        note.fingerings = note.fingerings.map(settingAbcjsFace)
                    }
                }
                for lyric in chord.lyrics.indices {
                    chord.lyrics[lyric].properties.fill(face: serif, size: 11, style: [.bold])
                }
                voice.elements.updateValue(at: index) { $0 = .chord(chord) }
            default:
                break
            }
        }
    }

    /// A fingering keeps its font overrides as the source's `<face>` and `<size>`.
    private static func settingAbcjsFace(_ fingering: Fingering) -> Fingering {
        guard fingering.role == .fingering else { return fingering }
        var fingering = fingering
        for (name, value) in [("face", sans), ("size", "9")]
            where !fingering.preservedMarkup.contains(where: { $0.name == name })
        {
            fingering.preservedMarkup.append(PreservedXML(name: name, text: value))
        }
        return fingering
    }
}

extension TextProperties {
    fileprivate mutating func fill(face: String, size: Double, style: FontStyleSet) {
        self.face = self.face ?? face
        self.size = self.size ?? size
        self.style = self.style ?? style
    }
}
