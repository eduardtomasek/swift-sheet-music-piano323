import SheetMusicCore

/// The numbers a decoder calculates with, and the ranges it can calculate with safely.
///
/// A damaged file can hold any number. `Int` arithmetic traps when it overflows, and a trap cannot be caught, so
/// such a file would end the whole process. Applying the limits to the parsed tree once keeps them in one place
/// instead of in every calculation. The ranges cover everything real music uses.
///
/// Text that is not a number passes: each decoder has its own fallback for it.
public struct XMLNumberLimits: Sendable {
    /// Ranges by element name, or by `element@attribute`.
    public typealias Ranges = [String: ClosedRange<Double>]

    /// Rows up to a note's last verse are padded, so an absurd verse number would fill the memory.
    public static let maxVerse = 100

    /// The fault to report, for example `"musicxml.number.outOfRange"`.
    public let code: String
    /// Without these numbers there is no coherent score: the file is refused.
    let required: Ranges
    /// The rest of the score is readable without these: the number is dropped, as if the file did not have it.
    let droppable: Ranges

    public init(code: String, required: Ranges, droppable: Ranges) {
        self.code = code
        self.required = required
        self.droppable = droppable
    }

    /// The tree without the droppable numbers out of range, and where they were. Throws
    /// `SheetMusicError.malformedScore` for a required one.
    public func apply(to root: XMLTreeNode) throws -> (root: XMLTreeNode, dropped: [String]) {
        var dropped: [String] = []
        var pending = [root]
        while let node = pending.popLast() {
            for (location, text) in Self.values(of: node) {
                if isOutOfRange(text, required[location]) {
                    throw SheetMusicError.malformedScore(
                        ScoreFault(code: code, message: "number out of range in \(location)", location: location),
                    )
                }
                if isOutOfRange(text, droppable[location]) { dropped.append(location) }
            }
            pending.append(contentsOf: node.children)
        }
        return (dropped.isEmpty ? root : withoutDroppable(root), dropped)
    }

    private static func values(of node: XMLTreeNode) -> [(location: String, text: String)] {
        [(node.name, node.text)] + node.attributes.map { ("\(node.name)@\($0.key)", $0.value) }
    }

    private func isOutOfRange(_ text: String, _ range: ClosedRange<Double>?) -> Bool {
        // `contains` is false for a NaN too.
        guard let range, let number = Double(text) else { return false }
        return !range.contains(number)
    }

    /// Recursion is safe here, `XMLTreeParser` limits the depth.
    private func withoutDroppable(_ node: XMLTreeNode) -> XMLTreeNode {
        func keeps(_ child: XMLTreeNode) -> Bool {
            !isOutOfRange(child.text, droppable[child.name])
        }
        return XMLTreeNode(
            name: node.name,
            attributes: node.attributes.filter { !isOutOfRange($0.value, droppable["\(node.name)@\($0.key)"]) },
            text: node.text,
            children: node.children.filter(keeps).map(withoutDroppable),
            mixedContent: node.mixedContent?.compactMap { item in
                guard case let .element(child) = item else { return item }
                return keeps(child) ? .element(withoutDroppable(child)) : nil
            },
        )
    }
}
