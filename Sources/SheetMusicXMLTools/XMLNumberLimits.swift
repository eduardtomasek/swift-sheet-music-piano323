import SheetMusicCore

/// The numbers a decoder calculates with, and the ranges it can calculate with safely.
///
/// A damaged file can hold any number. `Int` arithmetic traps when it overflows, and a trap cannot be caught, so
/// such a file would end the whole process. Checking the parsed tree once keeps the limits in one place instead of
/// in every multiplication. The ranges are far wider than real music needs.
///
/// Text that is not a number passes: each decoder has its own fallback for it.
public struct XMLNumberLimits: Sendable {
    /// Ranges by element name.
    let elements: [String: ClosedRange<Double>]
    /// Ranges by element name, then attribute name.
    let attributes: [String: [String: ClosedRange<Double>]]
    /// The fault to report, for example `"musicxml.number.outOfRange"`.
    let code: String

    public init(
        code: String,
        elements: [String: ClosedRange<Double>],
        attributes: [String: [String: ClosedRange<Double>]] = [:],
    ) {
        self.code = code
        self.elements = elements
        self.attributes = attributes
    }

    /// Throws `SheetMusicError.malformedScore` for the first number out of its range.
    public func check(_ root: XMLTreeNode) throws {
        var pending = [root]
        while let node = pending.popLast() {
            if let range = elements[node.name] {
                try check(node.text, in: range, location: node.name)
            }
            if let ranges = attributes[node.name] {
                for (name, range) in ranges {
                    guard let text = node.attributes[name] else { continue }
                    try check(text, in: range, location: "\(node.name)@\(name)")
                }
            }
            pending.append(contentsOf: node.children)
        }
    }

    private func check(_ text: String, in range: ClosedRange<Double>, location: String) throws {
        // `contains` is false for a NaN too.
        guard let number = Double(text), !range.contains(number) else { return }
        throw SheetMusicError.malformedScore(
            ScoreFault(code: code, message: "number out of range in \(location)", location: location),
        )
    }
}
