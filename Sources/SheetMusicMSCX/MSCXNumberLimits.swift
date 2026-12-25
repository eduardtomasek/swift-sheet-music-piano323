import SheetMusicXMLTools

extension XMLNumberLimits {
    static let mscx = XMLNumberLimits(
        code: "mscx.number.outOfRange",
        required: [
            "Division": 0 ... 1_000_000,
            "accidental": -100 ... 100,
            "actualNotes": 0 ... 1000,
            "concertKey": -100 ... 100,
            "dots": 0 ... 4,
            "normalNotes": 0 ... 1000,
            "pitch": -1000 ... 1000,
            "sigD": 1 ... 1024,
            "sigN": 0 ... 1000,
            "tpc": -100 ... 100,
        ],
        droppable: [
            "base": -100 ... 100,
            "bass": -100 ... 100,
            "bottomTpc": -100 ... 100,
            "bracket@col": -1000 ... 1000,
            "fretOffset": -1000 ... 1000,
            "frets": 1 ... 100,
            "level": -1000 ... 1000,
            "no": -100 ... Double(maxVerse),
            "point@pitch": -1_000_000 ... 1_000_000,
            "root": -100 ... 100,
            "strings": 0 ... 100,
            "topTpc": -100 ... 100,
        ],
    )
}
