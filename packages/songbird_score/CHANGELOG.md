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
