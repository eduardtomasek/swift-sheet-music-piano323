import SheetMusicXMLTools

extension XMLNumberLimits {
    static let musicXML = XMLNumberLimits(
        code: "musicxml.number.outOfRange",
        elements: [
            "actual-notes": 0 ... 1000,
            "alter": -3 ... 3,
            "beat-type": 1 ... 1024,
            "beats": 0 ... 1000,
            "display-octave": -1 ... 10,
            "divisions": 0 ... 1_000_000,
            "duration": -100_000_000 ... 100_000_000,
            "fifths": -100 ... 100,
            "midi-channel": 0 ... 1000,
            "midi-program": 0 ... 1000,
            "normal-notes": 0 ... 1000,
            "octave": -1 ... 10,
            "offset": -100_000_000 ... 100_000_000,
            "staff": 0 ... 100,
            "staves": 0 ... 100,
        ],
        attributes: [
            "clef": ["number": 0 ... 100],
        ],
    )
}
