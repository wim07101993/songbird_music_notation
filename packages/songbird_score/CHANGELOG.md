## Unreleased

- New `Measure.printedVoicesOn`: the voices that print a note or a rest on a
  staff. `Beaming.applyStemDirections` goes by it, so a voice that is alone to
  be seen is no longer stemmed as one of two because a hidden chord, a
  direction or a chord symbol of another voice is on its staff.
- New `Chord.printStem`, false for a note that is written without a stem.
- `AccidentalResolver.applyTo` takes the `DirectionSpans` of the part, and
  with them works out the accidentals of the notes under an octave line at the
  pitch they are written at. A note that ends one tie and starts the next is
  held on, and gets no accidental of its own.
- `Measure.eventsInOrder` keeps events that are level in the order they were
  entered, also in a measure of more than thirty-two events. The grace notes
  before a note could come out in another order.
- `C6/9` is read as a chord symbol, where it was refused for the bass it does
  not name.
- Undoing `SetDurationCommand` gives a rest that filled its measure back as
  one.
- The orchestral demo beams and stems its piano one staff at a time, and the
  showcase states which side of a measure its barlines are on.
- A note keeps what is said of the way it is played where that comes with a
  value: `Note.bends`, `hole`, `arrow`, `handbell`, `harmonMute`, `tap` and
  `otherTechnical`, with the new types `Bend`, `Hole`, `Arrow`,
  `HandbellTechnique`, `HarmonMute`, `Tap` and `OtherTechnical`. `Note.copy`
  keeps them. `Chord.technicals` still names each of them.
- New spanners `HammerOn` and `PullOff` join the two noteheads they run
  between, as `Tie` does, and carry what is written over them.
- A lyric keeps the syllables that share its note apart, in
  `Lyric.joinedSyllables`. `Lyric.printedText` is what is printed under the
  note, the syllables with the sign of their elision between them, and
  `Lyric.syllabicOfLastSyllable` says whether a hyphen follows the note.
- Breaking: `Ornament.tremolo` is gone. A tremolo is `Chord.tremolo`, which
  says how many strokes it has and of which kind it is.
- Breaking: `MetronomeDirection.beatUnit` and `secondBeatUnit` are a
  `NoteType`, where they were the name MusicXML has for one.

## 0.2.1

- No functional change; released alongside the other packages.

## 0.2.0

- `Note` carries `fingering`, `pluck`, `harmonic` and `parentheses`, and
  `Note.copy` keeps them along with `string`, `fret`, `printObject` and
  `printSpacing`. `Rest.copy` keeps `printObject` and `printSpacing`.
- `Chord.size` records the size a note's type is printed at, and
  `Chord.isCueSized` says whether it is drawn small for either reason a file
  can give.
- `Slur.lineStyle` and `Tie.lineStyle` say whether a curve is solid, dashed
  or dotted.
- `BracketDirection` is the start or stop of a line drawn along the staff,
  such as the one after a barré. **It is a new kind of `DirectionType`, so a
  `switch` over every kind needs a case for it.**
- A `Direction` created without a placement goes above the staff when it
  opens an 8va.
- `DirectionSpans` pairs the start of each octave line and bracket of a part
  with its stop, and says how far from where it sounds a note under an
  octave line is written. Lines on different staves are paired apart, so two
  that share a number do not end one another.
- `Beaming.applyStemDirections` takes those `spans`, and turns the stem of a
  note under an octave line by where the note is written.
- `Harmony.parseSymbol` reads "N.C.", and a chord of kind `none` prints as
  "N.C." rather than as its root.
- The showcase score has a guitar part and a second section, in six-eight,
  with a case for each of the above. It ends on a spread chord that has an
  accidental.

## 0.1.2

- A `Direction` created without a placement now goes above the staff when it
  is a tempo marking (a metronome mark, or a direction carrying a playback
  tempo), a rehearsal mark, a segno or a coda. Every other direction still
  defaults to below.

## 0.1.1

- No functional change; released to exercise automated publishing.

## 0.1.0

- Initial release: score model, music-theory primitives, transposition and the
  undoable edit command stack.
