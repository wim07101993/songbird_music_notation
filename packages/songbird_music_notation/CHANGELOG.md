## Unreleased

- `renderScoreToImage` and `renderScoreToPng` paint the background up to the
  edges of the picture. The last row and column of pixels were partly
  see-through, a thin line on a dark background, where the layout did not end
  on a whole pixel.

## 0.3.0

- New `renderScoreToPdf`: a score engraved on sheets of a `PaperSize`, as the
  bytes of a PDF file. The music is drawn as outlines and stays sharp at any
  size. Words are pictures at 600 dots to the inch, and cannot be searched.
- New `renderScoreToPng`: a layout as the bytes of a PNG file.
- The package depends on `archive`, which compresses what is in a PDF.
- A voice that moves between the two staves of an instrument has its notes
  joined by one beam, between the staves where the hands are apart. Each staff
  used to draw its own notes, with a flag where a beam began or ended on the
  other.
- How a chord is to be played is drawn where the font has a sign for it: an
  up-bow, a down-bow, a snapped string, a thumb position and ten more.
- A note written without a stem (`Chord.printStem`) has neither stem nor
  flag, and a group of such notes has no beam.
- A tuplet that begins or ends on a rest is bracketed from the rest, and from
  the place of a rest the file hides. One that a voice plays on two staves of
  an instrument is written once, by the staff it begins on, past the notes of
  both.
- Whether voices share a staff is decided by what is printed on it. A voice
  beside a hidden one, or beside a direction entered in another voice, keeps
  its marks by its noteheads and has its ties bowed away from its stems.
- A whole or a half rest on a staff of one line hangs from and lies on that
  line. A rest that a file places has its dot beside it, and a rest between a
  melody and a bass stays between them.
- The dots of a chord with a second in it are past all of its notes, and so is
  the room the spacing keeps for them. The dots of a voice that steps aside
  for such a chord are past it too.
- A slur over whole notes begins and ends at their noteheads.
- A dynamic stands clear of an octave line that runs on from the system
  before, and an `8va` written between two notes starts over the first it
  moves. One written after the last note of its measure begins where the
  music of the measure ends, not over that note.
- A hairpin runs from where it is written to where its stop is written, also
  between two notes: `MeasureSlot.xFor` gives a moment at which nothing is
  written its place between the moments around it, up to the end of the
  measure, which the new `MeasureSlot.duration` tells. A hairpin stands on
  one line with the dynamic it leads to and begins after words written at its
  start. Hairpins that meet are all drawn, however many a line holds, and none
  is moved along for the one before it. One that is broken over two systems is
  open where it is broken, one without a stop ends with its system, and the
  opening is as wide as the `spread` of the file.
- A dynamic the font has no sign for (`DynamicsDirection.otherText`) is
  written in words.
- A tempo mark has its parentheses, a second note where it sets one note
  equal to another, and what the file gives for a number that is none
  (`MetronomeDirection.perMinuteText`).
- Grace notes: a finger number is beside its own grace note; a beam is drawn
  clear of a grace note among the notes it joins; and a group keeps its beam
  when a beamed pair of grace notes is in it.
- A flag is given its room by the stem the note is drawn with, and an
  accidental of a voice that steps aside has room after a flagged note.
- Chord symbols in a measure nobody plays in each have a place, and a symbol
  written on the lower staff of a part is drawn over the top one.
- A multi-measure rest ends at a rest with a fermata over it, and is found in
  a second block of attributes. `SystemLayout.measureAtX` gives the measure
  the bar is drawn in for a point past the end of such a line.
- `SystemLayout.measureAtX` gives no measure for a point left of the first
  one, where the part is named. A click there with the note tool wrote a note
  in the last measure of the line.
- A measure that asks for a new page begins a system. A line of one-note
  measures ends on the margin, not past it.
- With `EngravingStyle.hideEmptyParts`, the music of a system begins after the
  clefs and keys of the parts that are in it, and a direction that prints
  nothing does not keep its part.
- A system that ends before a measure with a barline of its own still ends in
  a barline, the plain barline of a volta is not drawn at the head of the
  next, and the barlines between the staves are those on them.
- In tablature, a slur of the upper of two voices is bowed away from the
  staff, and a click on a fret number finds its note.
- A short dashed curve is still seen to be broken.
- The staves of an instrument that a beam or a slur runs between are engraved
  with what the other holds in view. A slur keeps clear of such a beam and of
  the stems that go to it, on the side the file asks for, and the staves are
  set apart for what is written between them. A slur between two staves is
  drawn by the staff it begins on and is among that staff's elements, no
  longer among `SystemLayout.elements`. A beam or a slur that reaches past
  the outer staves of the instrument has its room there, and a note that is
  held from one staff into the other has its tie.
- The two halves of a slur or a tie that is broken over two systems are bowed
  the same way. Each went by the stem of the note it had.
- What a file says of the way one note is played is drawn: a hole, a harmon
  mute, a handbell, an arrow, a tap, a brass bend, a flip, a smear and a
  technique without a name, each with its sign or its words. A bend is written
  as how far it goes (`full`, `½`). A tap and a bend are written over a
  tablature too. An arrow that points two ways or goes round in a circle is
  not drawn: the font has no sign for one.
- A hammer-on and a pull-off are drawn: a curve from the one note to the
  other, with `H`, `P` or the letter the file writes over it. Under a slur
  that joins the same notes it is the letter alone.
- The syllables that share a note are all printed, run together by an
  undertie from the music font or by the sign the file writes, and the note
  is given the room for them.
- A tremolo is drawn with as many strokes as it has, through the part of the
  stem that is free between the notehead and the flag or the beams. A note
  without a stem has it on the side its stem would be on, and a buzz roll has
  its own sign. It was three strokes over the staff.
- New `LayoutEngine.measure` and `LayoutEngine.layoutMeasured`: a score is
  measured once, as a `MeasuredScore`, and laid out to as many widths as
  wanted. `ScoreController` does so, and a new width or zoom no longer
  measures the score again. `MeasuredScore.scoreHasKeptItsMeasures` tells
  whether the score still has the parts and measures that were measured.
  `layoutMeasured` throws a `StateError` when it has not, and
  `ScoreController` measures such a score again.
- `ScoreController` lets go of the system breaks of a score the first time it
  draws one part of it alone, not the second, and a layout asked for straight
  after `execute`, `undo`, `redo` or `replaceScore` is of the score as it is
  then, also after a command that failed half way. An edit made through the
  controller engraves the score once, not twice.
- `MusicScoreEditor` opens the syllables that share a note as they are
  printed, and keeps them all when one of them is corrected.
- A layout of infinite `width` gives every line the width of its music. With
  a break in the score it did not end.
- The page of a score without measures is as high as its margins. Its height
  could be less than nothing.
- `ScorePainter` draws what stands over or under the staves of a system when
  the staves themselves are out of view: a volta, a tempo, a chord symbol.
- A staff of one line has barlines that reach a space over and under it.
  They had no length.
- A double bar before a measure that opens with a repeat is one sign with it
  inside a system: the first line of the double bar, and the heavy stroke of
  the repeat where the second would be. They were four strokes side by side.
  At the end of a line the double bar is whole and the repeat opens the next.
- A fermata is past the end of the stem of its note where the stem is on its
  side, and past the flag, the beam, the accent and the notes of another
  voice that are in its way. It was a space and a half from the notehead
  whichever way the stem went, and was drawn through the stem.
- A beam is drawn past a note of its group that has nothing to print, a grace
  note stands where it would without a hidden one written after it, and a
  grace note without notes is left out. The first and the last stopped the
  layout.
- New `GlyphElement.leftOfOrigin`, for a glyph the font centres on the point
  it is drawn from: the box of a mark over a note is where its ink is.
- A grace note is given its room by the stem it is drawn with, which is that
  of the note it decorates.
- Breaking: `SpacingEngine`, `MeasureSpacing`, `SpacingColumn` and
  `StaffMeasure` are no longer exported. They are how the engine works, and
  nothing that is exported takes or gives one.

## 0.2.1

- New `EngravingStyle.hideEmptyParts`: a part is left out of the systems in
  which it has nothing but rests. Off by default. A part with a chord symbol
  or a direction in the system stays, and a system in which nobody plays keeps
  every part.
- A part is named in full in the first system it is in, which with parts left
  out is not always the first system of the score.
- A chord symbol where no note begins has a place of its own, instead of being
  written over the note before it and whatever chord is there.
- Slurs and ties of voices that share a staff are bowed away from each other,
  on the side of their stems, unless the file says otherwise. They used to be
  drawn through the other voice.
- A repeat that opens a system stands after the clef, key and time signature
  instead of in front of them.
- A closing repeat followed by an opening one is drawn as one sign, sharing
  the thick stroke.
- The stems under three beams or more are lengthened for the extra beams, so
  that the beams no longer reach the noteheads.
- A beam crosses the stem of another voice instead of being moved past the end
  of it, which drew the stems of a middle voice out to twice their length. It
  is not moved past a rest of another voice either: the rest is written on the
  far side of the beam.
- Where voices share a staff, the rests of the upper voice are moved up out of
  the way of the notes and those of the lowest down, with white between them.
  They were all moved down, and could touch the notehead above. A rest of a
  voice in the middle stays between the voices around it. A whole-measure rest
  keeps clear of the notes it is drawn between, and the dots of a rest move
  along with it. A whole or half rest off the staff has the piece of line it
  belongs to.
- New `MeasureSlot.openingBarlineRight`.

## 0.2.0

- An octave line is drawn: the `8va`, `8vb`, `15ma` or `15mb` sign, a dashed
  line as far as the passage reaches and a hook where it ends, carried on
  over a system break. The notes under it are written at the octave the line
  asks for rather than the one they sound at, and a click under it resolves
  to the pitch drawn there.
- A bracket direction is drawn: the dashed line after a barré, hooked the way
  each end asks for.
- The finger that stops a note is written before its notehead, and before
  its accidental if it has one. Plucking fingers, string numbers and the
  circle of a harmonic are drawn above the note they belong to. All of them
  come from the music font.
- A run of grace notes ends before the accidental and the finger number of
  the note it leads into, instead of being drawn across them.
- A run of measures a file marks as a multi-measure rest is printed as one
  measure with an H-bar and the count over it, as far as every part is silent
  and nothing in the run has to be printed.
- Noteheads and accidentals are drawn in parentheses when the file asks.
- The accidentals of a chord stand in columns as wide as the widest one in
  each, so a wide accidental no longer reaches across the one beside it.
- The wavy line of a spread chord, and the bracket of one that is not to be
  spread, stand before the chord's accidentals and before a notehead on the
  far side of its stem, instead of being drawn across them.
- Slurs and ties are drawn dashed or dotted when the file says they are.
- Notes whose type is marked `size="cue"` are drawn small.
- Two voices on the same note share one notehead, with a stem each way,
  instead of two heads side by side. Two whole notes, which have no stems to
  tell them apart, stay side by side.
- Chord symbols over short notes are given the room to be read one at a
  time, and "N.C." is written where a chart asks for no chord.
- Words at the end of a system end at the margin instead of running off the
  page. In a measure longer than the page they stay at their note.
- The dot of a dotted beat in a tempo mark stands beside its notehead.
- The hook of a sixteenth at the end of a beam runs parallel to the beam.
- Key signatures are written in the pattern each clef has, so the sharps of
  a tenor, alto or bass clef stand where a reader of that clef expects them.
- New `ElementRole` values `parenthesis`, `technique`, `octaveLine` and
  `directionLine`. **A `switch` over every `ElementRole` needs a case for
  each of the four.**
- New `CurveElement.lineStyle`, `SpacingColumn.fingeringExtent` and
  `SpacingEngine.inkLeftOf`. `SpacingEngine.planMeasure` takes the
  `DirectionSpans` of each part, which `songbird_score` provides.
- **Requires `songbird_score` and `songbird_smufl` 0.2.0.**

## 0.1.2

- Tempo markings, rehearsal marks, segni and codas without a placement are
  drawn above the staff instead of below it.
- `ScoreController` exposes its defaults as `defaultZoom`, `defaultMinZoom`,
  `defaultMaxZoom` and `defaultBaseStaffSpace`, for reuse by consumers.
- Material widgets come from `package:material_ui` instead of the deprecated
  `package:flutter/material.dart`. **Requires Flutter 3.47 or later.**

## 0.1.1

- No functional change; released to exercise automated publishing.

## 0.1.0

- Initial release: layout engine, SMuFL painter, and the viewing, zooming,
  transposing and editing widgets.
