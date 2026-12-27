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
- Breaking: `Lyric.text` and `Lyric.syllabic` mean something else for a note
  that is sung to several syllables. `Lyric.text` is the first of them, where
  it was all of them, and `Lyric.syllabic` says where the first falls in its
  word, where it said that of the last. The syllables after the first are
  kept apart in `Lyric.joinedSyllables`. `Lyric.printedText` is what is
  printed under the note, the syllables with the sign of their elision
  between them, and `Lyric.syllabicOfLastSyllable` says whether a hyphen
  follows the note.
- `SetLyricCommand` keeps the syllables that share a note. The text it is
  given is split at the signs that join them, the undertie and the sign each
  elision of the lyric it replaces had, and the `name`, `extend` and
  `placement` of that lyric are kept. It used to make one syllable of them
  and to drop the rest.
- Breaking: `Score.credits` is a list of `Credit`, where it was a list of
  `String`. A `Credit` keeps the page it is on (`page`), what it is (`types`)
  and its `words`, each a `CreditWords` with its `text`, its place
  (`defaultX`, `defaultY`), how it is set (`justify`, `halign`, `valign`) and
  its face (`fontFamily`, `fontSize`, `fontWeight`, `fontStyle`).
  `Credit.text` is all of its words, and `Credit.ofText` makes a credit of
  words alone.
- New `ScoreDefaults.staffDistanceByStaff`: the distance that is said of one
  staff of a part, by the number of that staff.
- New `MetronomeDirection.perMinuteText`: what stands right of the equals
  sign where it is not a number, such as `c. 120` or `132-144`.
- Breaking: a class that extends `Spanner` has to implement the new
  `Spanner.copyBetween`, a marking like it between two other events.
  `Score.copy` uses it and keeps the slurs, ties, hammer-ons, pull-offs and
  tuplets of the score, between the copies of their notes. It left them all
  behind.
- `DeleteEventsCommand`, `ReplaceWithRestCommand` and
  `DeleteMeasuresCommand` take the slurs, ties, hammer-ons and pull-offs of
  what they remove with them, and untie the note that was tied to it. Undo
  puts all of it back. They left lines behind that ran to notes no longer in
  the score.
- `ReplaceWithRestCommand` puts each rest where its note stood among the
  events of the measure, keeps the bracket of a tuplet that began or ended on
  the note, and makes no rest of a grace note. Undoing it or
  `DeleteEventsCommand` puts every event back where it stood.
- `Beaming.applyTo` beams each voice of each staff on its own where it is
  told neither, and takes the beam from a note its rule leaves on its own. It
  took all the notes of a measure for one line, and left the beams of a file
  on the notes it did not beam.
- `Beaming.applyStemDirections` takes `keepStated`. With it, a stem that has
  a direction keeps it, and the notes beamed to it take that direction.
- `AccidentalResolver`: a pitch that is held over from the measure before
  and struck again later in the measure gets its accidental. Being held on
  was taken for the pitch having been said in this measure.
- The orchestral demo gives the middle one of three equal notes in a row
  both of its ties.
- `DirectionSpans` pairs the start of each hairpin with its stop too, by
  their number and their staff, as it does an octave line and a bracket.
- The showcase score has two more measures, the seventh and the eighth: a
  pause before a double bar, and a measure that opens with a repeat and is
  played twice. The pianist's right hand holds its pause in two voices, one
  over a stem that goes up and one under a stem that goes down.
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
