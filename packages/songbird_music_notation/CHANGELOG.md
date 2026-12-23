## Unreleased

- New `EngravingStyle.hideEmptyParts`: a part is left out of the systems in
  which it has nothing but rests. Off by default. A part with a chord symbol
  or a direction in the system stays, and a system in which nobody plays keeps
  every part.
- A part is named in full in the first system it is in, which with parts left
  out is not always the first system of the score.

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
