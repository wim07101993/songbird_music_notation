## Unreleased

- A voice that moves between the two staves of an instrument has its notes
  joined by one beam, between the staves where the hands are apart. Each staff
  used to draw its own notes, with a flag where a beam began or ended on the
  other.
- How a chord is to be played is drawn where the font has a sign for it: an
  up-bow, a down-bow, a snapped string, a thumb position and ten more.
- A note written without a stem (`Chord.printStem`) has neither stem nor
  flag.
- A tuplet that begins or ends on a rest is bracketed from the rest.
- Whether voices share a staff is decided by what is printed on it. A voice
  beside a hidden one, or beside a direction entered in another voice, keeps
  its marks by its noteheads and has its ties bowed away from its stems.
- A whole or a half rest on a staff of one line hangs from and lies on that
  line. A rest that a file places has its dot beside it, and a rest between a
  melody and a bass stays between them.
- The dots of a chord with a second in it are past all of its notes, and so is
  the room the spacing keeps for them.
- A slur over whole notes begins and ends at their noteheads.
- A dynamic stands clear of an octave line that runs on from the system
  before, and an `8va` written between two notes starts over the first it
  moves.
- Hairpins that meet are all drawn, however many a line holds: directions at
  one place keep their order in a system of more than thirty-two.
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
  longer among `SystemLayout.elements`.
- What a file says of the way one note is played is drawn: a hole, a harmon
  mute, a handbell, an arrow, a tap, a brass bend, a flip, a smear and a
  technique without a name, each with its sign or its words. A bend is written
  as how far it goes (`full`, `½`). A tap and a bend are written over a
  tablature too. An arrow that points two ways or goes round in a circle is
  not drawn: the font has no sign for one.
- A hammer-on and a pull-off are drawn: a curve from the one note to the
  other, with `H`, `P` or the letter the file writes over it.
- The syllables that share a note are all printed, run together by an
  undertie from the music font or by the sign the file writes, and the note
  is given the room for them.
- A tremolo is drawn through the stem of its note with as many strokes as it
  has, and over a note without a stem. It was three strokes over the staff.
- New `LayoutEngine.measure` and `LayoutEngine.layoutMeasured`: a score is
  measured once, as a `MeasuredScore`, and laid out to as many widths as
  wanted. `ScoreController` does so, and a new width or zoom no longer
  measures the score again.
- `ScoreController` lets go of the system breaks of a score the first time it
  draws one part of it alone, not the second, and a layout asked for straight
  after `execute`, `undo`, `redo` or `replaceScore` is of the score as it is
  then.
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
