#if canImport(CoreGraphics)
    import CoreGraphics
#endif
import SheetMusicCore
import SheetMusicFoundation

// Fingerings in `EngraverStyle.abcjs`: one row per staff side and system instead of a stack at each chord.

extension LayoutEngine {
    /// Lifts a fermata over the fingering that shares its column: the digits stand nearest the note.
    private static func liftFermatas(
        over stacks: [(measure: Int, indices: [Int], edge: CGFloat)],
        in measures: inout [UntranslatedMeasure], staff: Int, sp: CGFloat,
    ) {
        for stack in stacks {
            let elements = measures[stack.measure].perStaffElements[staff] ?? []
            let digits = stack.indices.compactMap { index -> CGPoint? in
                guard case let .staffText(_, origin, _, _, _, _, _, _, _) = elements[index] else { return nil }
                return origin
            }
            guard let top = digits.map(\.y).min(), let x = digits.first?.x else { continue }
            for (i, element) in elements.enumerated() {
                guard case let .fermata(subtype, origin, anchor) = element, abs(origin.x - x) < sp * 2.5,
                      origin.y < sp * 2 else { continue }
                // 1.4 sp for the digit, 1.2 sp from the fermata's center to its lower edge and the gap.
                measures[stack.measure].perStaffElements[staff]?[i] = .fermata(
                    subtype: subtype, origin: CGPoint(x: origin.x, y: min(origin.y, top - sp * 2.6)), anchor: anchor,
                )
            }
        }
    }

    /// The side a fingering belongs to: its chord's stem side among several voices, else the staff half it stands in.
    private static func isFingeringAbove(_ origin: CGPoint, in elements: [LayoutElement], sp: CGFloat) -> Bool {
        var voices: Set<Int> = []
        var nearest: (distance: CGFloat, up: Bool)?
        for case let .chord(notes, _, stem, _, _, _, _, voice, _, _, _) in elements {
            voices.insert(voice)
            for note in notes where abs(note.origin.x - origin.x) < sp * 2 {
                let distance = abs(note.origin.y - origin.y)
                if distance < nearest?.distance ?? .infinity { nearest = (distance, stem == .up) }
            }
        }
        if voices.count > 1, let nearest { return nearest.up }
        return origin.y < sp * 4
    }

    /// Sets each staff's plain fingerings in one row per side and system: above, over the highest of them and of the
    /// stems; below, under the lowest. A chord's stack moves as one.
    static func alignFingerings(in measures: inout [UntranslatedMeasure], metrics: StaffMetrics) {
        let sp = metrics.sp
        for staff in Set(measures.flatMap(\.perStaffElements.keys)) {
            for above in [true, false] {
                var stacks: [(measure: Int, indices: [Int], edge: CGFloat)] = []
                var limits: [CGFloat] = []
                for (m, measure) in measures.enumerated() {
                    var byColumn: [Int: [(index: Int, y: CGFloat)]] = [:]
                    let elements = measure.perStaffElements[staff] ?? []
                    for (i, element) in elements.enumerated() {
                        if case let .staffText(_, origin, _, .fingering, _, _, _, _, _) = element,
                           isFingeringAbove(origin, in: elements, sp: sp) == above
                        {
                            byColumn[Int((origin.x / sp).rounded()), default: []].append((i, origin.y))
                        } else if case let .chord(notes, duration, stem, stemOrigin, _, _, isBeamed, _, _, _, _)
                            = element,
                            duration != .whole, duration != .breve, duration != .measure, (stem == .up) == above
                        {
                            let ys = notes.map(\.origin.y)
                            let tip = above ? (ys.min() ?? 0) - sp * 3.5 : (ys.max() ?? 0) + sp * 3.5
                            limits.append(isBeamed ? stemOrigin.y : tip)
                        } else if case let .articulation(_, origin, isAbove, _) = element, isAbove == above {
                            limits.append(origin.y + (above ? -sp : sp) * 0.4)
                        }
                    }
                    for stack in byColumn.values {
                        let ys = stack.map(\.y)
                        stacks.append((m, stack.map(\.index), (above ? ys.max() : ys.min()) ?? 0))
                    }
                }
                guard !stacks.isEmpty else { continue }
                // The origin is the text's bottom edge, so a row below the staff also needs the digit's height.
                let row = above
                    ? min(stacks.map(\.edge).min() ?? 0, (limits.min() ?? .infinity) - sp * 0.3)
                    : max(stacks.map(\.edge).max() ?? 0, (limits.max() ?? -.infinity) + sp * 2)
                for stack in stacks {
                    for i in stack.indices {
                        guard case let .staffText(
                            text, origin, color, style, anchor, placement, properties, identity, rich,
                        ) = measures[stack.measure].perStaffElements[staff]?[i] else { continue }
                        measures[stack.measure].perStaffElements[staff]?[i] = .staffText(
                            text: text, origin: CGPoint(x: origin.x, y: origin.y + row - stack.edge), color: color,
                            style: style, anchor: anchor, placement: placement, properties: properties,
                            identity: identity, richText: rich,
                        )
                    }
                }
                if above { liftFermatas(over: stacks, in: &measures, staff: staff, sp: sp) }
            }
        }
    }
}
