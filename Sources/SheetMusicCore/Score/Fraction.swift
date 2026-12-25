import SheetMusicFoundation

/// A rational number used for note durations and time positions.
/// C++: `mu::engraving::Fraction`
///
/// Both parts stay within ±2^30, so that comparing or adding two fractions cannot overflow an `Int`. No real music
/// gets near the limit. A damaged file does, and there the closest fraction within it stands in.
public struct Fraction: Hashable, Sendable {
    public let numerator: Int
    public let denominator: Int

    public init(numerator: Int, denominator: Int) {
        precondition(denominator > 0, "Fraction denominator must be positive")
        let g = Self.gcd(numerator.magnitude, denominator.magnitude)
        // `g` is at most `denominator`, so it fits an `Int`.
        let n = numerator / Int(g)
        let d = denominator / Int(g)
        guard n.magnitude > Self.limit || d > Self.limit else {
            self.numerator = n
            self.denominator = d
            return
        }
        let value = Double(n) / Double(d)
        let limit = Double(Self.limit)
        let scale = max(min((limit / abs(value)).rounded(.down), 1_048_576), 1)
        self.numerator = Int(min(max((value * scale).rounded(), -limit), limit))
        self.denominator = Int(scale)
    }

    private static let limit = 1 << 30

    /// Decode from a `"N/D"` string (the mscx `<duration>` form). Returns nil if malformed.
    public init?(mscxString: String) {
        let parts = mscxString.split(separator: "/")
        guard parts.count == 2,
              let n = Int(parts[0]),
              let d = Int(parts[1]),
              d > 0 else { return nil }
        self.init(numerator: n, denominator: d)
    }

    /// The fraction-of-a-whole-note that `ticks` represents at `division` PPQ — the inverse of
    /// `ticks(division:)`, which is `numerator * 4 * division / denominator`. Reduced by this type's own gcd, so
    /// 960 ticks at 480 PPQ is `1/2`; the gcd is taken on `abs(numerator)`, so a negative tick count keeps its
    /// sign (a spanner's `<fractions>` is routinely negative — see `Spanner.offsets(from:to:in:)`).
    init(ticks: Int, division: Int) {
        self.init(numerator: ticks, denominator: 4 * division)
    }

    /// Number of MIDI ticks this fraction-of-a-whole-note represents at the given PPQ division.
    /// A whole note = 4 quarter notes = 4 * division ticks.
    public func ticks(division: Int) -> Int {
        numerator * 4 * division / denominator
    }

    public static func + (lhs: Fraction, rhs: Fraction) -> Fraction {
        let d = lhs.denominator * rhs.denominator
        let n = lhs.numerator * rhs.denominator + rhs.numerator * lhs.denominator
        return Fraction(numerator: n, denominator: d)
    }

    public static func - (lhs: Fraction, rhs: Fraction) -> Fraction {
        let d = lhs.denominator * rhs.denominator
        let n = lhs.numerator * rhs.denominator - rhs.numerator * lhs.denominator
        return Fraction(numerator: n, denominator: d)
    }

    public static func += (lhs: inout Fraction, rhs: Fraction) {
        lhs = lhs + rhs
    }

    public static func -= (lhs: inout Fraction, rhs: Fraction) {
        lhs = lhs - rhs
    }

    private static func gcd(_ a: UInt, _ b: UInt) -> UInt {
        var (a, b) = (a, b)
        while b != 0 {
            (a, b) = (b, a % b)
        }
        return a == 0 ? 1 : a
    }
}
