import SheetMusicCore
import SheetMusicFoundation
import SheetMusicXMLTools

/// Pairs `<slur type="start">` with `<slur type="stop">` by `number` while the measure walker crosses one `<part>`,
/// into the begin-side `Spanner`s `Chord.spanners` stores. An unpaired start or stop drops silently, as in
/// `MusicXMLGlideTracker`.
///
/// `<backup>` lets a file write a slur's stop before its start (they stand in different voices), so a stop with no
/// open start waits for a start earlier on the clock. A slur between staves is dropped: the begin side's offsets name
/// a position on its own staff only. A slur that starts on a grace note takes its stop with it but is not imported.
struct MusicXMLSlurTracker {
    /// The chord or rest a slur mark stands on, and where it starts.
    struct Location {
        let staffIndex: Int
        let measureIndex: Int
        /// Positional voice index inside the built `Measure.voices`.
        let voiceIndex: Int
        let elementIndex: Int
        /// Onset within the measure.
        let tick: Fraction
    }

    struct Attachment {
        let start: Location
        let spanner: Spanner
    }

    private enum Start {
        case chord(Location)
        case grace
    }

    private var starts: [Int: Start] = [:]
    private var stops: [Int: Location] = [:]
    private(set) var attachments: [Attachment] = []

    /// `location` is nil for a grace note.
    mutating func consume(noteNode: XMLTreeNode, at location: Location?) {
        let slurs = noteNode.all("notations").flatMap { $0.all("slur") }
        // Stops first: a chord may end one slur and begin the next under the same number, in either order.
        for number in numbers(in: slurs, type: "stop") {
            switch starts.removeValue(forKey: number) {
            case let .chord(start):
                if let location { attach(from: start, to: location) }
            case .grace:
                continue
            case nil:
                if let location { stops[number] = location }
            }
        }
        for number in numbers(in: slurs, type: "start") {
            guard let location else {
                starts[number] = .grace
                continue
            }
            if let stop = stops.removeValue(forKey: number), Self.precedes(location, stop) {
                attach(from: location, to: stop)
            } else {
                starts[number] = .chord(location)
            }
        }
    }

    private func numbers(in slurs: [XMLTreeNode], type: String) -> [Int] {
        slurs.filter { $0.attributes["type"] == type }.map { Int($0.attributes["number"] ?? "1") ?? 1 }
    }

    private static func precedes(_ lhs: Location, _ rhs: Location) -> Bool {
        lhs.measureIndex != rhs.measureIndex
            ? lhs.measureIndex < rhs.measureIndex
            : lhs.tick.precedes(rhs.tick)
    }

    private mutating func attach(from start: Location, to end: Location) {
        guard start.staffIndex == end.staffIndex, Self.precedes(start, end) else { return }
        let fractions = end.tick - start.tick
        attachments.append(Attachment(start: start, spanner: Spanner(
            kind: .slur,
            rawType: Spanner.Kind.slur.rawValue,
            nextMeasuresOffset: end.measureIndex - start.measureIndex,
            nextFractionsOffset: fractions.isZeroTick ? nil : fractions,
        )))
    }
}

extension MusicXMLMeasureWalker {
    /// Slur marks on this note, at the chord or rest it belongs to (a breath may follow that in the voice) and that
    /// chord's onset, which a tuplet's padding may have moved past where the note was read.
    static func recordSlurs(
        _ child: XMLTreeNode, staffIdx: Int, voice: String, state: MusicXMLMeasureState,
        glideTracker: inout MusicXMLGlideTracker,
    ) {
        let builder = state.builders[staffIdx]
        guard let voiceIdx = builder.voicePositionIndex(forVoice: voice),
              let chordIdx = builder.elements(forVoice: voice).lastIndex(where: {
                  if case .chord = $0 { true } else { false }
              })
        else { return }
        glideTracker.slurs.consume(noteNode: child, at: MusicXMLSlurTracker.Location(
            staffIndex: staffIdx, measureIndex: state.measureIndex, voiceIndex: voiceIdx, elementIndex: chordIdx,
            tick: state.chordStart,
        ))
    }

    /// Hangs each paired slur on the chord or rest it starts on. Runs before the directions are spliced in, while the
    /// recorded element indices still hold.
    static func applySlurs(_ attachments: [MusicXMLSlurTracker.Attachment], to measures: inout [[Measure]]) {
        for attachment in attachments {
            let start = attachment.start
            var voice = measures[start.staffIndex][start.measureIndex].voices[start.voiceIndex]
            guard case var .chord(chord) = voice.elements[start.elementIndex] else { continue }
            chord.spanners.append(attachment.spanner)
            voice.elements.updateValue(at: start.elementIndex) { $0 = .chord(chord) }
            measures[start.staffIndex][start.measureIndex].voices[start.voiceIndex] = voice
        }
    }
}
