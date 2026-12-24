## Unreleased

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
