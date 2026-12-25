import SheetMusicCore
import SheetMusicFoundation
import SheetMusicXMLTools

/// The score's repeat endings, read from `<barline><ending>`. MusicXML repeats them in every part, while the model
/// keeps a volta once, at the head of the first staff's bar (`SpannerPlacement`), so they are taken from the first
/// part that writes any.
///
/// Files are not always complete, and MusicXML has no diagnostic channel, so the fallbacks are silent:
/// - an ending still open when the next one starts, or at the score's end, closes there — the last one after its
///   first bar, because nothing says how far it goes;
/// - a stop with no open ending is ignored.
struct MusicXMLVoltas {
    struct Volta: Equatable {
        /// The numbers in `number="1, 2"`; empty for an ending printed without a number.
        let endings: [Int]
        /// The element's own text, which is what the page prints; `nil` leaves the label to the numbers.
        let text: String?
        let isPrinted: Bool
        let first: Int
        /// The last bar under the bracket.
        var last: Int
        /// A `stop` ends with a hook, a `discontinue` leaves the line open.
        var isClosed: Bool
    }

    let voltas: [Volta]

    init(partNodes: [XMLTreeNode]) {
        voltas = partNodes.lazy.map(Self.read).first { !$0.isEmpty } ?? []
    }

    private static func read(_ part: XMLTreeNode) -> [Volta] {
        var voltas: [Volta] = []
        var open: Volta?
        func close(last: Int, isClosed: Bool) {
            guard var volta = open else { return }
            volta.last = max(last, volta.first)
            volta.isClosed = isClosed
            voltas.append(volta)
            open = nil
        }
        for (index, measure) in part.all("measure").enumerated() {
            for barline in measure.all("barline") {
                for ending in barline.all("ending") {
                    switch ending.attributes["type"] {
                    case "start":
                        close(last: index - 1, isClosed: false)
                        open = volta(ending, measure: index)
                    case "stop", "discontinue":
                        // A stop on the left bar line ends the bracket before this bar.
                        let last = barline.attributes["location"] == "left" ? index - 1 : index
                        close(last: last, isClosed: ending.attributes["type"] == "stop")
                    default:
                        continue
                    }
                }
            }
        }
        close(last: open?.first ?? 0, isClosed: false)
        return voltas
    }

    private static func volta(_ ending: XMLTreeNode, measure: Int) -> Volta {
        let numbers = (ending.attributes["number"] ?? "").split { $0 == "," || $0 == " " }
        let text = ending.text.trimmingWhitespaceAndNewlines()
        return Volta(
            endings: numbers.compactMap { Int($0) }.filter { $0 > 0 }, text: text.isEmpty ? nil : text,
            isPrinted: ending.attributes["print-object"] != "no", first: measure, last: measure, isClosed: false,
        )
    }

    /// `parts` with the voltas on the first staff, each as a begin side and an end marker, the way a MuseScore file
    /// carries them. The end marker of one bracket precedes the begin side of the next.
    func applied(to parts: [Part], lengths: MusicXMLMeasureLengths) -> [Part] {
        guard !voltas.isEmpty, let staff = parts.first?.staves.first else { return parts }
        var measures = staff.measures
        let measureLengths = measures.indices.map { lengths.length(ofMeasure: $0) ?? .zeroTick }
        // From the last one, so each goes to the head of its bar without counting those already placed.
        for volta in voltas.reversed() {
            guard measures.indices.contains(volta.first), measures.indices.contains(volta.last) else { continue }
            let spanner = volta.spanner
            let payload = MusicXMLDirectionEvent.Payload.voice(.spanner(spanner))
            guard let pair = MusicXMLSpannerPairing.closed(
                spanner,
                begin: MusicXMLDirectionEvent(measure: volta.first, staff: 0, tick: .zeroTick, payload: payload),
                end: MusicXMLDirectionEvent(
                    measure: volta.last, staff: 0, tick: measureLengths[volta.last], payload: payload,
                ),
                measureLengths: measureLengths, edit: MusicXMLSpannerStopEdit(),
            ) else { continue }
            insert(pair.end, atEnd: pair.end.measure == volta.last, into: &measures)
            insert(pair.begin, atEnd: false, into: &measures)
        }
        var result = parts
        result[0].staves.updateValue(at: 0) { $0.measures = measures }
        return result
    }

    /// Puts `event`'s spanner at the head or the end of the bar's first voice.
    private func insert(_ event: MusicXMLDirectionEvent, atEnd: Bool, into measures: inout [Measure]) {
        guard case let .voice(element) = event.payload, !measures[event.measure].voices.isEmpty else { return }
        // The slots are not identified yet (`assignMissingIDs` runs after), so rebuilding loses nothing.
        let elements = measures[event.measure].voices[0].elements.values
        let extended = atEnd ? elements + [element] : [element] + elements
        measures[event.measure].voices[0].elements = IdentifiedArray(extended)
    }
}

extension MusicXMLVoltas.Volta {
    fileprivate var spanner: Spanner {
        var spanner = Spanner(
            kind: .volta, rawType: Spanner.Kind.volta.rawValue, voltaEndings: endings, visible: isPrinted,
            beginText: text.map(MusicXMLFormattedWords.escaped),
        )
        if isClosed { spanner.lineProperties = Spanner.LineProperties(endHook: .hook90) }
        return spanner
    }
}
