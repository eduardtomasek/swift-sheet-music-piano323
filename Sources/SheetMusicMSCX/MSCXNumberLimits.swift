import SheetMusicXMLTools

extension XMLNumberLimits {
    static let mscx = XMLNumberLimits(
        code: "mscx.number.outOfRange",
        elements: [
            "Division": 0 ... 1_000_000,
            "accidental": -100 ... 100,
            "actualNotes": 0 ... 1000,
            "bass": -100 ... 100,
            "bottomTpc": -100 ... 100,
            "concertKey": -100 ... 100,
            "dots": 0 ... 4,
            "fretOffset": -1000 ... 1000,
            "level": -1000 ... 1000,
            "normalNotes": 0 ... 1000,
            "pitch": -1000 ... 1000,
            "root": -100 ... 100,
            "sigD": 1 ... 1024,
            "sigN": 0 ... 1000,
            "strings": 0 ... 100,
            "topTpc": -100 ... 100,
            "tpc": -100 ... 100,
        ],
        attributes: [
            "bracket": ["col": -1000 ... 1000],
            "point": ["pitch": -1_000_000 ... 1_000_000],
        ],
    )
}
