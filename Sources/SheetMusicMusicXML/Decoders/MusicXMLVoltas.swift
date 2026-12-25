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
/// - a stop with no open ending is ignored;
/// - a bar begins one ending at most: the first, or the last start when none of them stops there. Playback follows one
///   per bar (`RepeatListBuilder`);
/// - an ending that runs past the first staff's last bar ends with it.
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
                        guard voltas.last?.first != index else { continue }
                        if open?.first == index { open = nil }
                        close(last: index - 1, isClosed: false)
                        open = volta(ending, measure: index)
                    case let type? where type == "stop" || type == "discontinue":
                        // A stop on the left bar line ends the bracket before this bar.
                        let last = barline.attributes["location"] == "left" ? index - 1 : index
                        close(last: last, isClosed: type == "stop")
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
        var heads: [Int: [VoiceElement]] = [:]
        var tails: [Int: [VoiceElement]] = [:]
        for volta in voltas {
            guard measures.indices.contains(volta.first) else { continue }
            let last = min(volta.last, measures.count - 1)
            let spanner = volta.spanner
            let payload = MusicXMLDirectionEvent.Payload.voice(.spanner(spanner))
            guard let pair = MusicXMLSpannerPairing.closed(
                spanner,
                begin: MusicXMLDirectionEvent(measure: volta.first, staff: 0, tick: .zeroTick, payload: payload),
                end: MusicXMLDirectionEvent(
                    measure: last, staff: 0, tick: measureLengths[last], payload: payload,
                ),
                measureLengths: measureLengths, edit: MusicXMLSpannerStopEdit(),
            ), case let .voice(begin) = pair.begin.payload, case let .voice(end) = pair.end.payload else { continue }
            heads[pair.begin.measure, default: []].append(begin)
            if pair.end.measure == last {
                tails[pair.end.measure, default: []].append(end)
            } else {
                heads[pair.end.measure, default: []].append(end)
            }
        }
        for index in Set(heads.keys).union(tails.keys) where !measures[index].voices.isEmpty {
            measures[index].voices[0] = Self.voice(
                measures[index].voices[0], after: heads[index] ?? [], before: tails[index] ?? [],
            )
        }
        var result = parts
        result[0].staves.updateValue(at: 0) { $0.measures = measures }
        return result
    }

    /// `voice` between `head` and `tail`. Its tuplets still name their notes by index (`assignMissingIDs` runs
    /// after), so they move with them.
    private static func voice(
        _ voice: Voice, after head: [VoiceElement], before tail: [VoiceElement],
    ) -> Voice {
        func moved(_ endpoint: TupletEndpoint) -> TupletEndpoint {
            if case let .index(index) = endpoint { .index(index + head.count) } else { endpoint }
        }
        let tuplets = voice.tuplets.values.map { tuplet in
            var copy = tuplet
            copy.first = moved(tuplet.first)
            copy.last = moved(tuplet.last)
            return copy
        }
        return Voice(elements: head + voice.elements.values + tail, tuplets: tuplets)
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
