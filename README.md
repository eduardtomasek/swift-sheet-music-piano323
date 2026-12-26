# swift-sheet-music, Piano 323 fork

> **This is a fork.** The library is the work of Kiichi Ito:
> [jiyimeta/swift-sheet-music](https://github.com/jiyimeta/swift-sheet-music).
> This fork starts from the original's version **4.55.0**
> (commit `ca49812405772d6cbd4d4a830f29a0fe185a42ab`, 2026-12-19) and adds the
> 18 changes described below. It is not affiliated with or endorsed by the
> original author. If you do not need these changes, use the original.

swift-sheet-music reads MuseScore and MusicXML files, lays the music out, draws it
in SwiftUI and plays it. Its own documentation is kept unchanged in
[README.upstream.md](README.upstream.md); everything there still applies except for
the changes listed here. Its badges, installation URL and releases belong to the
original, not to this fork.

## Why the fork exists

Piano 323 is a piano-learning project with a website and a native app for macOS and
iOS. The website draws its music with [abcjs](https://github.com/paulrosen/abcjs).
The app needs the same sheets to look the same way, while swift-sheet-music follows
MuseScore's conventions. Most of the changes close that gap.

No abcjs code is included. The changes reproduce how its output looks.

## What is different

| # | Change | Applies |
|---|---|---|
| 1 | [Choice of engraving conventions](#1-choice-of-engraving-conventions) | off by default |
| 2 | [Measure numbers can be hidden](#2-measure-numbers-can-be-hidden) | off by default |
| 3 | [Fingerings and slurs from MusicXML](#3-fingerings-and-slurs-from-musicxml) | **always** |
| 4 | [Hairpins no longer run into the text below](#4-hairpins-no-longer-run-into-the-text-below) | **always** |
| 5 | [Fingerings in one row](#5-fingerings-in-one-row) | `.abcjs` |
| 6 | [Pedal line under the lyrics, unbroken](#6-pedal-line-under-the-lyrics-unbroken) | `.abcjs` |
| 7 | [Chord symbols in one row](#7-chord-symbols-in-one-row) | `.abcjs` |
| 8 | [Wider gaps between syllables](#8-wider-gaps-between-syllables) | `.abcjs` |
| 9 | [Lyrics stay off the brace](#9-lyrics-stay-off-the-brace) | `.abcjs` |
| 10 | [Rehearsal mark over the first note](#10-rehearsal-mark-over-the-first-note) | `.abcjs` |
| 11 | [Rests move clear of the other voice](#11-rests-move-clear-of-the-other-voice) | `.abcjs` |
| 12 | [Chord symbols from MusicXML](#12-chord-symbols-from-musicxml) | **always** |
| 13 | [Text like on the website](#13-text-like-on-the-website) | `.abcjs` |
| 14 | [Damaged files no longer end the process](#14-damaged-files-no-longer-end-the-process) | **always** |
| 15 | [Repeat endings from MusicXML](#15-repeat-endings-from-musicxml) | **always** |
| 16 | [Bar lines through both hands, endings over chord symbols](#16-bar-lines-through-both-hands-endings-over-chord-symbols) | `.abcjs` |
| 17 | [Pedal in the playback sequence](#17-pedal-in-the-playback-sequence) | off by default |
| 18 | [Transpositions from MusicXML](#18-transpositions-from-musicxml) | separate function |

With default options only changes 3, 4, 12, 14 and 15 have any effect. To turn on the rest:

```swift
let options = ScoreViewOptions(measureNumbers: .hidden, engraver: .abcjs)
```

Each change is one commit. In the pictures, *Before* is drawn by the commit just
before the change and *After* by the change itself, both with the same options
(`engraver: .abcjs`), so a picture shows that change and nothing else. Only the
picture of change 2 compares two settings instead. The music is in
[docs/fork/examples](docs/fork/examples). The tests of changes 5, 6, 7, 9, 11, 13 and 16 read the same
examples, so the pictures and the tests describe the same thing.

## The changes

### 1. Choice of engraving conventions

*Off by default · commit `a7c4d9bf`*

**What.** A new option `ScoreViewOptions.engraver` with the values `.museScore` (the default) and `.abcjs`.

**Why.** The two programs disagree on where some marks belong, and neither is wrong. Changing the layout outright would have broken it for everyone who wants MuseScore's look, and the original's tests that pin that look.

**How.** The option travels inside `StaffMetrics`, which every layout pass already receives, and is part of the layout cache keys, so switching it never serves an old layout. The abcjs code lives in its own `LayoutEngine+Abcjs….swift` files where possible, to keep merging new versions of the original easy. On its own this commit changes no output; changes 5 to 11 and 13 use it.

### 2. Measure numbers can be hidden

*Off by default · commit `c9ceadff`*

**What.** A new case `MeasureNumberPolicy.hidden`.

**Why.** The original always numbers at least the first measure of every line. The website shows no numbers.

**How.** `drawsLabel` returns `false` for the new case before it looks at anything else. Code that switches over `MeasureNumberPolicy` without a `default` has to handle the new case.

![Two lines of music, before with the numbers 1 and 5 at the line starts, after without them. This example switches from the default policy to hidden](docs/fork/images/measure-numbers.png)

### 3. Fingerings and slurs from MusicXML

*Always on · commit `6b7a9d09`*

**What.** The MusicXML import now reads `<fingering>` and `<slur>`.

**Why.** The original could already draw both, but its MusicXML import skipped them. Piano exercises are of little use without fingerings.

**How.** Fingerings go onto their own notes. A new `MusicXMLSlurTracker` pairs slur starts and ends by number across the whole part, also when the file writes the end first. Slurs between two staves and slurs that start on a grace note are left out. Covered by `MusicXMLSlurFingeringTests`.

![A short melody, before without and after with fingerings and slurs](docs/fork/images/fingerings-and-slurs.png)

### 4. Hairpins no longer run into the text below

*Always on · bug fix · commit `dd7cf28a`*

**What.** Crescendo and diminuendo wedges reserve the height they are drawn with.

**Why.** The layout counted a wedge as 1.4 staff spaces tall, but drew it 2 spaces tall. Text placed under a wedge therefore ended up inside it.

**How.** `SpannerGeometry.segmentThickness` returns the drawn height including the stroke. One existing hit-testing test expected the wrong height and was corrected (`ScoreHitTesterElementTests`).

![Letters under two hairpins, before crossed by the wedge, after clear of it](docs/fork/images/hairpin-height.png)

### 5. Fingerings in one row

*Only with `engraver: .abcjs` · commit `25ccf097`*

**What.** All fingerings of a line stand in one row above the staff, or one below it.

**Why.** In MuseScore's style each number stands close to its own note, so the numbers jump up and down and may touch a stem. In a row they read like a line of text.

**How.** After a line is laid out, `alignFingerings` finds the outermost fingering, stem and articulation on each side of the staff and moves the row past them. A chord's numbers move together, and a fermata moves above them. Covered by `EngraverStyleLayoutTests`.

![Notes of various heights, before with uneven fingerings touching stems, after with all in one row](docs/fork/images/fingerings-in-a-row.png)

### 6. Pedal line under the lyrics, unbroken

*Only with `engraver: .abcjs` · commit `59393ba2`*

**What.** The pedal line runs below the lyrics and does not stop at a bar line where the pedal changes.

**Why.** Between the notes and the words the line separates a syllable from its note. The gap at the bar line looks as if the pedal were up, although it only changes on the next note.

**How.** Pedals are placed after lyrics instead of before them. A pedal that ends on a bar line with a change is drawn on to the first note of the next bar. A line cut by a line break runs to the edge of its last bar. Covered by `EngraverStyleLayoutTests`.

![Three bars with lyrics, before with three separate pedal brackets above the words, after with one line below them](docs/fork/images/pedal-line.png)

### 7. Chord symbols in one row

*Only with `engraver: .abcjs` · commit `3fb8d873`*

**What.** All chord symbols of a line stand at the same height.

**Why.** The original lifts only the symbols that would hit a high note, so a line of chords is uneven.

**How.** The symbols of a staff are lifted as one group, by as much as the highest one needs. In the picture the symbols are added in code, because the MusicXML import skipped `<harmony>` before change 12. Covered by `EngraverStyleLayoutTests`.

![Chord symbols C, Am, F, G7, C, before at different heights, after in one row](docs/fork/images/chord-symbols.png)

### 8. Wider gaps between syllables

*Only with `engraver: .abcjs` · commit `78de5d37`*

**What.** At least 0.6 staff spaces between two words and 1.3 around a hyphen (0.25 and 0.5 in the original).

**Why.** In dense passages the words nearly touched and the hyphens stuck to them.

**How.** `lyricsPairWidth` uses the wider gaps, so the notes move apart to make room. A line may therefore hold fewer bars. Covered by `EngraverStyleTests`.

![Dense lyrics, before with cramped hyphens, after with more room](docs/fork/images/lyric-gaps.png)

### 9. Lyrics stay off the brace

*Only with `engraver: .abcjs` · commit `2b9d33d9`*

**What.** A long word at the start of a line moves right so that it does not reach over the brace, and a hyphen carried over from the previous line is left out when it has no room of its own.

**Why.** A long word is centered under its note, and the first note of a line stands close to the brace. The carried-over hyphen was squeezed against the word.

**How.** `keepLyricsOffBrace` moves the word as far as the next word leaves room, together with its hyphens and the line that shows a held syllable. Covered by `EngraverStyleLayoutTests`.

![Three lines, before with a hyphen stuck to the word der and the word strengthened over the brace, after with neither](docs/fork/images/lyrics-at-the-brace.png)

### 10. Rehearsal mark over the first note

*Only with `engraver: .abcjs` · commit `f75d97a9`*

**What.** A rehearsal mark starts at the first note of its bar.

**Why.** The original puts it at the start of the bar, which on the first line means over the clef.

**How.** The mark takes the position of the bar's first beat, and so does the text cursor shown before a new mark is typed. Covered by `EngraverStyleTests`.

![Marks A and B, before over the clef and the bar line, after over the first notes](docs/fork/images/rehearsal-mark.png)

### 11. Rests move clear of the other voice

*Only with `engraver: .abcjs` · commit `51928e6a`*

**What.** In bars with two voices, a rest moves away from the notes of the other voice.

**Why.** The original keeps rests at a fixed height for each voice, where they can land on top of a note.

**How.** `clearRestsOfOtherVoices` moves the rest up or down by whole staff spaces, depending on its voice, until it is 1.8 spaces from the nearest note. A quarter rest is tall enough that it may still just touch a note, as the first rest in the picture does. Covered by `EngraverStyleLayoutTests`.

![Two voices, before with rests drawn over the notes, after with the rests moved down](docs/fork/images/rests-between-voices.png)

### 12. Chord symbols from MusicXML

*Always on · commit `bd448fe3`*

**What.** The MusicXML import now reads `<harmony>`: root, kind, added or altered degrees and bass.

**Why.** The original can draw chord symbols, but its MusicXML import skipped them.

**How.** `MusicXMLHarmonyDecoder` builds the symbol and it is placed at the clock plus `<offset>`, the same way as directions. The kind's own text wins over the built-in suffix, and an unknown kind without a text shows its root alone. Hidden symbols and symbols without a root are left out. Covered by `MusicXMLHarmonyTests`.

### 13. Text like on the website

*Only with `engraver: .abcjs` · commit `06bfa2f6`*

**What.** Fingerings, chord symbols and words over the staff are set in Helvetica, lyrics, tempo and rehearsal marks in Times New Roman. "rit." is a plain word without a dashed line.

**Why.** These are abcjs's default fonts. Apple systems already have both, so an app does not need to bundle MuseScore's font Edwin.

**How.** `settingAbcjsText` fills in the font before the layout starts, only where the score does not set its own. A gradual tempo change keeps its label and loses its line. Covered by `EngraverStyleLayoutTests`.

![A line of music, before with bold serif text and a dashed line after rit., after with lighter text and no line](docs/fork/images/text-like-the-website.png)

### 14. Damaged files no longer end the process

*Always on · commit `9827de8c`*

**What.** A MusicXML or MuseScore file with an impossible number the music depends on (`<alter>1e30</alter>`, a time signature over 0), with elements nested over 200 deep or with tuplets nested over four deep is refused with an error. An impossible number elsewhere (loudness, a chord symbol, a fret diagram) is corrected or dropped and the rest of the file is read; for MuseScore files it is also reported as a diagnostic.

**Why.** Such numbers overflowed an `Int` and deep nesting overflowed the stack. Swift ends the whole process then, and an app cannot catch it. The app opens files from users.

**How.** `XMLNumberLimits` goes through the parsed tree once, before decoding. Its ranges are in `MusicXMLNumberLimits` and `MSCXNumberLimits`. `Fraction` keeps both its parts within 2^30, so adding and comparing durations cannot overflow. Covered by `DamagedFileTests`. This handles every crash found by putting extreme values into the test files, which does not prove there is no other.

### 15. Repeat endings from MusicXML

*Always on*

**What.** The MusicXML import now reads `<ending>`: the brackets over a first and a second ending, with their numbers or their own text.

**Why.** The original can draw them, but its MusicXML import skipped them. Without them the page does not show that the end is different the second time.

**How.** `MusicXMLVoltas` takes the endings from the first part that has any and puts them on the first staff, where a MuseScore file keeps them. An ending without a stop closes before the next one, or after its first bar when there is none. Covered by `MusicXMLVoltaTests`.

### 16. Bar lines through both hands, endings over chord symbols

*Only with `engraver: .abcjs`*

**What.** A bar line, repeat signs and the final bar included, runs through all staves of one instrument. The brackets over a first and a second ending stand above the chord symbols, in one row.

**Why.** The original draws every staff's bar lines on their own, so the two staves of a piano look like two instruments. It places the brackets after everything else and without looking at what is there, so they were drawn across the chord symbols.

**How.** `barLineJoins` adds plain strokes between neighboring staves of a part where both have the same bar line. Endings are placed together with the other lines, after the chord symbols. The renderers are not changed. Covered by `EngraverStyleBarLineTests`.

### 17. Pedal in the playback sequence

*Only with `includingSustainPedal: true`*

**What.** `MidiRenderer.renderForPlayback(score:includingSustainPedal:)` can add the written pedals to the sequence, as controller 64.

**Why.** The original builds the pedal events but keeps them internal, because its Android and Windows players may not lift the pedal on stop. Piano 323 plays the sequence itself and can.

**How.** One new parameter with the original behavior as default. Covered by `PedalMidiTests`.

### 18. Transpositions from MusicXML

**What.** `MusicXMLParser.transpositions` says how many semitones above or below its written pitch each instrument sounds, from the first `<transpose>` of the part.

**Why.** The original ignores `<transpose>`, so a clarinet in B flat plays a tone too high.

**How.** A separate function. The score itself keeps the written pitches, because layout and export would shift them if the transposition were stored in it. Covered by `MusicXMLTranspositionTests`.

### Tests only: the audio memory test no longer fails at random

**What.** `HostedSynthRealTimeTests`, which checks that playback keeps no new memory
while it renders, measures its own thread instead of the whole process.

**Why.** Other tests run beside it, and their memory was counted too. In a full run it
failed now and then although nothing was wrong.

**How.** It counts allocations and frees through libmalloc's `malloc_logger` hook and
first checks that the counter works. The library itself is not changed.

## Known limits

- `engraver` is not passed on to the Android, Windows and web interfaces or to
  `SheetMusicPages`. They always use MuseScore's conventions, and show measure numbers
  at line starts even when `.hidden` is asked for.
- The fork has only been built and tested on macOS. iOS, Android, Windows and
  WebAssembly are untested.

## Working with the fork

The fork keeps the original's full history. To see everything it changes in the code:

```bash
git diff 4.55.0 -- Sources Tests
```

To move to a newer version of the original:

```bash
git remote add upstream https://github.com/jiyimeta/swift-sheet-music   # once
git fetch upstream --tags
git merge <version>
swift test
```

After such a merge, update the version named at the top of this file.

The original's GitHub Actions workflows and Dependabot settings are removed, so that
the fork never publishes the original's Android package or runs its nightly jobs.
Checks are run by hand: `swift test` and `swiftlint lint --strict --quiet`. Some of the
original's documents still mention the workflows. If a merge brings files in
`.github/workflows` or `.github/dependabot.yml` back, delete them again.

## License

MIT, as the original. The original copyright notice in [LICENSE](LICENSE) stays in
place, and the changes in this fork are released under the same terms. Bundled fonts
and other third-party parts are listed in [NOTICE](NOTICE).
