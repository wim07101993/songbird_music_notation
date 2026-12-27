## Unreleased

Reading:

- A whole rest as long as its measure is read as a measure rest. Read as a
  whole note long, it pushed the voices after it out of a measure in three
  eight.
- A note with `<stem>none</stem>` is read as one whose stem is not drawn
  (`Chord.printStem`), and a stem the file states stands when a note beside it
  leaves its own unsaid. A note that is beamed to it and states none takes
  its direction.
- A tuplet that begins or ends on a rest is read, with its ends on the rests.
- Blocks of `<attributes>` at the same place in a measure are read as one
  change, so the key and the metre of a second block are part of what the
  measure opens with.
- A note of a chord other than the first may carry what is said of the whole
  chord.
- Ties: one between notes without a pitch is read; one that another voice
  takes over outlasts a new one in its own voice; none is carried over a rest
  into another voice; and one that nothing ends is reported, with the note
  keeping what the file said of it.
- A tie over the barline is read where other notes follow the tied one in
  its measure, as in an arpeggio of which every note is held into a chord. A
  note that says it ends a tie which no note began keeps the end of that tie
  and is given its accidental, as is a pitch that is held over the barline
  and struck again later in the measure.
- Accidentals worked out for a note under an octave line come from where the
  note is written.
- Playback written under a held note, a `<sound>` with an `<offset>`, is heard
  where it was written.
- A bend, a hole, an arrow, a handbell, a harmon mute, a tap and a technique
  the format has no name for are read with what the file says of them, onto
  the note they are written on. Only their names were kept.
- A hammer-on and a pull-off are read as joining two notes, the ones on the
  same string where several are written at once. One that has only one of
  its ends is reported, and leaves the ones after it to their own notes.
- Breaking: `Lyric.text` and `Lyric.syllabic` mean something else for a note
  that is sung to several syllables, which are read apart. `Lyric.text` is
  the first of them, where it was all of them run together without the sign
  between them, and `Lyric.syllabic` is that of the first, where it was that
  of the last. `Lyric.printedText` is all of them with the signs between
  them, and `Lyric.syllabicOfLastSyllable` is what `Lyric.syllabic` was.
- A tremolo is read as `Chord.tremolo` only. It was also put among the
  ornaments of its chord, and so was in the chord twice.
- The two notes of a tremolo last half of what they are written as, also
  where the file leaves out the `<time-modification>` that says so. Each
  pushed what follows it half its length along.
- Slurs that meet on one note are read as two where the one that ends there
  begins in a voice written further down, and where a chord states the
  beginning of the second before the end of the first.
- A `<pedal>` that says nothing of its sign has one unless it is drawn as a
  line, as the format has it. It always had one.
- A `<per-minute>` that is not a number, such as `c. 120`, is read into
  `MetronomeDirection.perMinuteText`. It was dropped.
- A credit is read with its page, what it is, where it stands and the face
  it is set in. Breaking: `Score.credits` holds a `Credit` for each, where it
  held the words.
- A `<staff-layout>` with a `number` is read as the distance of that staff,
  into `ScoreDefaults.staffDistanceByStaff`. It was taken for the distance
  between all staves.
- Part groups are kept in the order they begin in, outermost first, and no
  longer in the order they end in.
- A `<sound>` in front of the first note of a voice is of that voice and its
  staff, not of the voice written before it.
- A rest without a `<type>` that is longer than a whole note and is not all
  there is of its voice in the measure is read as the rests that make up its
  length. It was taken for a rest that fills the measure.
- With `deriveBeams`, the voices of each staff are beamed on their own. The
  two hands of a piano were beamed as one line.
- A `<time-modification>` of no notes is reported and left out. It stopped
  the file from being read.
- A size or a tempo that is no finite number, `1e999`, is left out.

Writing:

- A rest keeps its place in a tuplet and the fermata over it; words keep their
  italic face; a chord that is not to be spread keeps its bracket; a chord
  symbol stays on its staff; a tuplet keeps its hidden number, its side and
  what it counts; a tablature staff keeps its tuning; and every note of a
  chord keeps the side its tie is bowed to.
- Slurs that meet on one note are written as two slurs, the one that ends
  before the one that begins. Slurs that are open at once are numbered
  apart, whatever numbers the score gives them: built in code they are all
  number 1, and were read back as one.
- A voice that moves between the staves is written in one pass, so its slurs
  keep their ends.
- A tremolo is written once, however often the score is saved.
- A direction the model has no name for no longer leaves a `<direction>`
  without a `<direction-type>` in the file, which no reader accepts. What is
  left of it is written as a `<sound>`.
- A barline is written on the side of the measure it is kept on.
- How a chord is to be played is written (`Chord.technicals`), and so is
  what a note says of it: how far its string is bent, the hole that is
  covered, the arrow, the handbell, the harmon mute, the tap and its hand,
  and the words or the sign of a technique without a name.
- Hammer-ons and pull-offs are written, on the two notes they join.
- Syllables that share a note are written with the elision between them. A
  lyric with an elision used to be written as one syllable.
- The header of a score is written: credits, page and system margins, staff
  distances and fonts. A credit is written with its page, what it is, where
  it stands and the face it is set in, so that a program which builds its
  title from the credits finds it again.
- A change of clef, key or metre in the middle of a measure is written where
  it is: under a note that is held over it, after a voice that has passed
  it, and in a measure that holds no note.
- A chord or a rest that begins before the one written before it has ended
  is written from where it begins. It was written after it, and every note
  that followed came out late.
- An instrument that states its transposition in semitones alone keeps it.
  It came out an octave off.
- A metronome mark is written with what stands right of its sign, a number
  or words, and with an empty `<per-minute>` where the score has neither: a
  mark of a note alone is not valid MusicXML.
- A size or a tempo that is no finite number is left out. It stopped the
  score from being saved.
- Also kept now: the instrument of a note, a key without a mode, the wings of
  a repeat, a fermata on a barline, the distances of a `<print>`, the
  enclosure of a rehearsal mark, the dots of the second note of a metronome
  mark, whether a pedal has a sign, the order of the part groups, and runs
  of spaces in text.

## 0.2.1

- The `<offset>` of a `<harmony>` is read, so the chords a file writes after a
  whole-measure rest stand over it where they belong instead of all at its
  end.
- A chord symbol or direction over the middle of a note or rest is written
  with its `<offset>`, where it used to move to the end of that note.
- A tie is followed into another voice when that is where the note is held on.
  It used to be dropped, or joined to a later note of the same pitch.

## 0.2.0

- Read and written: the `size` of a note's `<type>`, `parentheses` on a
  `<notehead>`, the `line-type` of a `<slur>` and a `<tied>`, `<bracket>`
  directions, and the `<fingering>`, `<pluck>` and `<harmonic>` of a note,
  for each note of a chord.
- A `<multiple-rest>` measure style is written back out.
- The `line-type` of a tie is read from, and written on, the `<tied>` that
  starts it, so a note that ends one tie and begins another keeps the two
  apart.
- A note under an `<octave-shift>` that has no `<stem>` gets the stem of
  where it is written, not of where it sounds.
- **Requires `songbird_score` 0.2.0.**

## 0.1.2

- A `<direction>` without a `placement` attribute is placed by its kind:
  tempo markings, rehearsal marks, segni and codas above the staff, everything
  else below. An explicit placement in the file is kept as it is.

## 0.1.1

- Moved to `xml` 7. `XmlName` is constructed through `XmlName.parts`
  and the schema tools ask for `namespaceUri` rather than the
  deprecated `namespace`.

## 0.1.0

- Initial release: MusicXML 4.0 reader and writer, a document model generated
  from the official XSD, and mapping to and from the songbird_score model.
