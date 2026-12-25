import SheetMusicCore
import SheetMusicFoundation
import SheetMusicXMLTools

/// `<harmony>`: a chord symbol from its `<root>`, `<kind>`, `<degree>`s and `<bass>`.
enum MusicXMLHarmonyDecoder {
    /// `nil` for a harmony without a readable `<root>` (a `<function>` or `<numeral>`), except the kind `none`, and
    /// for one marked `print-object="no"`.
    static func decode(_ node: XMLTreeNode) -> Harmony? {
        guard node.attributes["print-object"] != "no", let kind = node.first("kind") else { return nil }
        let value = kind.text.trimmingWhitespaceAndNewlines()
        if value == "none" { return Harmony(name: kind.attributes["text"] ?? "N.C.") }
        guard let root = tpc(node.first("root"), "root") else { return nil }
        let suffix = kind.attributes["text"] ?? (suffixes[value] ?? "") + node.all("degree").map(degree).joined()
        return Harmony(name: suffix, rootTpc: root, bassTpc: tpc(node.first("bass"), "bass"))
    }

    /// The tonal pitch class of `<root-step>` + `<root-alter>`, or of the bass's pair.
    private static func tpc(_ node: XMLTreeNode?, _ prefix: String) -> Int? {
        guard let step = node?.first("\(prefix)-step")?.text, let natural = PitchDecoder.naturalTpc(step) else {
            return nil
        }
        let alter = node?.first("\(prefix)-alter").flatMap { Double($0.text) } ?? 0
        guard (-3 ... 3).contains(alter) else { return nil }
        return natural + Int(alter) * 7
    }

    /// A `<degree>` as a suffix: "add9", "b5", "no3".
    private static func degree(_ node: XMLTreeNode) -> String {
        guard let value = node.first("degree-value")?.text else { return "" }
        let alter = node.first("degree-alter").flatMap { Double($0.text) } ?? 0
        let accidental = alter < 0 ? "b" : alter > 0 ? "#" : ""
        return switch node.first("degree-type")?.text {
        case "subtract": "no\(value)"
        case "alter": accidental + value
        default: "add\(accidental)\(value)"
        }
    }

    /// The suffix of a `<kind>` that names none itself. A kind missing here shows its root alone.
    private static let suffixes: [String: String] = [
        "minor": "m", "dominant": "7", "major-seventh": "maj7", "minor-seventh": "m7",
        "suspended-second": "sus2", "suspended-fourth": "sus4", "power": "5",
        "major-sixth": "6", "minor-sixth": "m6", "augmented": "aug", "augmented-seventh": "aug7",
        "diminished": "dim", "diminished-seventh": "dim7", "half-diminished": "m7b5", "major-minor": "mMaj7",
        "dominant-ninth": "9", "major-ninth": "maj9", "minor-ninth": "m9",
        "dominant-11th": "11", "dominant-13th": "13",
    ]
}
