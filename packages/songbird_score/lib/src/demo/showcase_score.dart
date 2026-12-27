import 'package:songbird_score/songbird_score.dart';

/// A short score built to exercise the awkward parts of engraving.
///
/// Fixtures of real music are good for checking that ordinary notes come out
/// right, and useless for the rest: the marks that go wrong are the ones that
/// have to find a height of their own — a clef that is not a treble clef, a
/// hairpin under a keyboard part, the dots of a repeat. This puts one of each
/// on the page, in a few measures, so that a look at it says whether they are
/// where they belong.
///
/// It is generated rather than kept as a file so that it can say plainly what
/// it is testing, and so that adding a case is a line of Dart rather than
/// thirty lines of XML.
///
/// It is in two sections. The first four measures are the marks every score
/// has. The seven after them are in six-eight, after a change of key and
/// metre. They begin with a silence, a pause before a double bar and a
/// measure that is played twice: two signs at one barline, and a pause on
/// the side of its note that the stem is on. The last three are the marks a
/// guitar part is full of and a renderer meets last: the bar that stands
/// for several of rest, the line of an 8va, the dashed bracket of a barré,
/// the figures for fingers and strings, two voices on one notehead, notes in
/// parentheses and at cue size, and a spread chord with an accidental before
/// it.
Score buildShowcaseScore() {
  final voice = Part(id: 'P1', name: 'Voice', abbreviation: 'V.');
  final viola = Part(id: 'P2', name: 'Viola', abbreviation: 'Vla.');
  final piano = Part(id: 'P3', name: 'Piano', abbreviation: 'Pno.');
  final guitar = Part(id: 'P4', name: 'Guitar', abbreviation: 'Gtr.');

  _buildVoice(voice);
  _buildViola(viola);
  _buildPiano(piano);
  _buildGuitar(guitar);

  _addMeasuresFiveAndSix(voice);
  _addMeasuresFiveAndSix(viola);
  _addMeasuresFiveAndSix(piano, staves: 2);
  _addMeasuresFiveAndSix(guitar);
  // One tempo for everybody, so it is written once, over the top staff — and
  // counted in dotted quarters, since that is the beat of the new metre.
  voice.measures[4].add(
    Direction(
      position: Fraction.zero,
      placement: Placement.above,
      types: const [
        MetronomeDirection(
          beatUnit: NoteType.quarter,
          beatUnitDots: 1,
          perMinute: 58,
        ),
      ],
    ),
  );

  _addMeasuresSevenAndEight(
    voice: voice,
    viola: viola,
    piano: piano,
    guitar: guitar,
  );

  _addVoiceCases(voice);
  _addViolaCases(viola);
  _addPianoCases(piano);
  _addGuitarCases(guitar);

  final score = Score(
    parts: [voice, viola, piano, guitar],
    // The piano's two staves are braced together; the whole score is
    // bracketed, which is a different mark and a different rule.
    partGroups: [PartGroup(number: '1', startPartIndex: 0, endPartIndex: 3)],
  );
  score.metadata
    ..movementTitle = 'A Page of Awkward Marks'
    ..creators.add(const Creator(type: 'composer', name: 'Songbird'));

  for (final part in score.parts) {
    final spans = DirectionSpans(part);
    for (var i = 0; i < part.measures.length; i++) {
      final context = part.contextAtMeasure(i);
      for (var staff = 1; staff <= context.staffCount; staff++) {
        // A voice and a staff at a time: beamed all at once, the long note
        // in a pianist's left hand stands between two eighths of the right
        // and breaks their beam.
        for (final voice in part.measures[i].voices) {
          Beaming.applyTo(
            part.measures[i],
            time: context.time,
            voice: voice,
            staff: staff,
          );
        }
        Beaming.applyStemDirections(
          part.measures[i],
          clef: context.clefFor(staff),
          staff: staff,
          spans: spans,
        );
      }
      AccidentalResolver.applyTo(
        part.measures[i],
        context: context,
        spans: spans,
      );
    }
  }
  return score;
}

Measure _measure(int number) => Measure(number: '$number');

Chord _note(
  String pitch,
  Fraction position,
  NoteType type, {
  int dots = 0,
  int staff = 1,
  int voice = 1,
  List<Articulation> articulations = const [],
  List<Ornament> ornaments = const [],
  List<Fermata> fermatas = const [],
  String? lyric,
  bool grace = false,
}) => Chord(
  position: position,
  staff: staff,
  voice: voice,
  notes: [Note(pitch: Pitch.parse(pitch))],
  rhythm: RhythmicDuration(type, dots: dots),
  articulations: articulations,
  ornaments: ornaments,
  fermatas: fermatas,
  grace: grace ? const GraceInfo(slash: true) : null,
  lyrics: lyric == null ? const [] : [Lyric(text: lyric)],
);

/// A singer's line: the marks that hang above and below a single staff.
void _buildVoice(Part part) {
  final first = _measure(1);
  first.attributes
    ..divisions = 4
    ..time = TimeSignature.simple(4, 4)
    ..clefs[1] = Clef.treble
    ..keys[allStaves] = const KeySignature(fifths: -1);
  first
    ..add(
      Direction(
        position: Fraction.zero,
        placement: Placement.above,
        types: const [
          MetronomeDirection(beatUnit: NoteType.quarter, perMinute: 88),
          WordsDirection('Andante', fontStyle: 'italic'),
        ],
      ),
    )
    ..add(
      Direction(
        position: Fraction.zero,
        placement: Placement.above,
        types: const [RehearsalDirection('A')],
      ),
    )
    ..add(
      Direction(
        position: Fraction.zero,
        types: const [
          DynamicsDirection([DynamicMark.p]),
        ],
      ),
    )
    ..add(
      _note(
        'F4',
        Fraction.zero,
        NoteType.quarter,
        articulations: [Articulation.staccato],
        lyric: 'Ev',
      ),
    )
    ..add(
      _note(
        'G4',
        Fraction(1, 4),
        NoteType.quarter,
        articulations: [Articulation.accent],
        lyric: 'ery',
      ),
    )
    ..add(
      _note(
        'A4',
        Fraction(1, 2),
        NoteType.quarter,
        articulations: [Articulation.tenuto],
        lyric: 'mark',
      ),
    )
    ..add(
      _note(
        'B4',
        Fraction(3, 4),
        NoteType.quarter,
        ornaments: [Ornament.trillMark],
        lyric: 'in',
      ),
    );

  final second = _measure(2)
    ..leftBarline = Barline(
      location: BarlineLocation.left,
      style: BarStyle.heavyLight,
      repeat: const Repeat(direction: RepeatDirection.forward),
    )
    ..add(
      Direction(
        position: Fraction.zero,
        types: const [WedgeDirection(WedgeType.crescendo)],
      ),
    )
    ..add(
      _note(
        'C5',
        Fraction.zero,
        NoteType.eighth,
        ornaments: [Ornament.mordent],
        lyric: 'its',
      ),
    )
    ..add(_note('D5', Fraction(1, 8), NoteType.eighth, lyric: 'own'))
    ..add(
      _note(
        'E5',
        Fraction(1, 4),
        NoteType.eighth,
        ornaments: [Ornament.turn],
        lyric: 'right',
      ),
    )
    ..add(_note('F5', Fraction(3, 8), NoteType.eighth, lyric: 'place'))
    ..add(
      Direction(
        position: Fraction.half,
        types: const [WedgeDirection(WedgeType.stop)],
      ),
    )
    ..add(
      _note(
        'G5',
        Fraction.half,
        NoteType.half,
        fermatas: [const Fermata()],
        lyric: 'now',
      ),
    );

  // Measures three and four are a first and a second ending: the repeat runs
  // back from the end of three, and four is played instead of it the second
  // time round. Its opening barline carries nothing but the volta's start,
  // which is a barline the page must not draw twice.
  final third = _measure(3)
    ..leftBarline = Barline(
      location: BarlineLocation.left,
      ending: const Ending(numbers: [1], type: EndingType.start),
    )
    ..rightBarline = Barline(
      style: BarStyle.lightHeavy,
      repeat: const Repeat(direction: RepeatDirection.backward, times: 2),
      ending: const Ending(numbers: [1], type: EndingType.stop),
    )
    ..add(
      Direction(
        position: Fraction.zero,
        types: const [
          DynamicsDirection([DynamicMark.ff]),
        ],
      ),
    )
    ..add(_note('E5', Fraction.zero, NoteType.quarter, grace: true))
    ..add(_note('F5', Fraction.zero, NoteType.half, dots: 1, lyric: 'and'))
    ..add(_note('E5', Fraction(3, 4), NoteType.quarter, lyric: 'then'));

  final fourth = _measure(4)
    ..leftBarline = Barline(
      location: BarlineLocation.left,
      ending: const Ending(numbers: [2], type: EndingType.start),
    )
    ..rightBarline = Barline(
      style: BarStyle.lightHeavy,
      ending: const Ending(numbers: [2], type: EndingType.stop),
    )
    ..add(
      Direction(
        position: Fraction.zero,
        placement: Placement.above,
        types: const [SegnoDirection(), CodaDirection()],
      ),
    )
    ..add(
      _note(
        'D5',
        Fraction.zero,
        NoteType.whole,
        fermatas: [const Fermata()],
        lyric: 'rest',
      ),
    );

  part.measures.addAll([first, second, third, fourth]);

  // A triplet in the second measure, bracketed, which has to find a height
  // clear of the beam it sits over.
  final triplet = second.events.whereType<Chord>().take(3).toList();
  for (final chord in triplet) {
    chord.rhythm = RhythmicDuration(
      chord.rhythm.type,
      timeModification: TimeModification.triplet,
    );
  }
  part.spanners
    ..add(Tuplet(start: triplet.first, end: triplet.last))
    ..add(Slur(start: triplet.first, end: triplet.last));
}

/// The clefs that are not a treble clef, including a change part way through.
void _buildViola(Part part) {
  const pitches = ['C4', 'D4', 'E4', 'F4'];
  for (var m = 0; m < 4; m++) {
    final measure = _measure(m + 1);
    if (m == 0) {
      measure.attributes
        ..divisions = 4
        ..time = TimeSignature.simple(4, 4)
        ..clefs[1] = Clef.alto
        ..keys[allStaves] = const KeySignature(fifths: -1);
    } else if (m == 1) {
      // A C clef on the fourth line rather than the third: the same glyph at a
      // different height, which is the case that gets it wrong.
      measure.attributes.clefs[1] = Clef.tenor;
    } else if (m == 2) {
      measure.attributes.clefs[1] = Clef.bass;
    } else if (m == 3) {
      measure.attributes.clefs[1] = Clef.alto;
    }
    if (m == 2) {
      measure.leftBarline = Barline(
        location: BarlineLocation.left,
        style: BarStyle.heavyLight,
        repeat: const Repeat(direction: RepeatDirection.forward),
      );
      measure.rightBarline = Barline(
        style: BarStyle.lightHeavy,
        repeat: const Repeat(direction: RepeatDirection.backward, times: 2),
      );
    }
    if (m == 3) measure.rightBarline = Barline(style: BarStyle.lightHeavy);
    for (var beat = 0; beat < 4; beat++) {
      measure.add(_note(pitches[beat], Fraction(beat, 4), NoteType.quarter));
    }
    part.measures.add(measure);
  }
}

/// Two staves of one instrument: the marks that belong to the part rather than
/// to either staff of it.
void _buildPiano(Part part) {
  for (var m = 0; m < 4; m++) {
    final measure = _measure(m + 1);
    if (m == 0) {
      measure.attributes
        ..divisions = 4
        ..staves = 2
        ..time = TimeSignature.simple(4, 4)
        ..clefs[1] = Clef.treble
        ..clefs[2] = Clef.bass
        ..keys[allStaves] = const KeySignature(fifths: -1);
    }
    if (m == 2) {
      measure.leftBarline = Barline(
        location: BarlineLocation.left,
        style: BarStyle.heavyLight,
        repeat: const Repeat(direction: RepeatDirection.forward),
      );
      measure.rightBarline = Barline(
        style: BarStyle.lightHeavy,
        repeat: const Repeat(direction: RepeatDirection.backward, times: 2),
      );
    }
    if (m == 3) measure.rightBarline = Barline(style: BarStyle.lightHeavy);

    // One hairpin written against the upper staff and another, later, against
    // the lower one — which is how exporters write them, and which used to put
    // the two at two different heights. They belong to the piano, not to its
    // right hand or its left, and being at different times they belong on the
    // same line as each other.
    if (m == 1 || m == 3) {
      final staff = m == 1 ? 1 : 2;
      final growing = m == 1;
      measure
        ..add(
          Direction(
            position: Fraction.zero,
            staff: staff,
            types: [
              WedgeDirection(
                growing ? WedgeType.crescendo : WedgeType.diminuendo,
              ),
            ],
          ),
        )
        ..add(
          Direction(
            position: Fraction(3, 4),
            staff: staff,
            types: const [WedgeDirection(WedgeType.stop)],
          ),
        );
    }
    if (m == 0) {
      measure
        ..add(
          Direction(
            position: Fraction.zero,
            placement: Placement.above,
            types: const [WordsDirection('con pedale')],
          ),
        )
        ..add(
          Direction(
            position: Fraction.zero,
            staff: 2,
            types: const [
              DynamicsDirection([DynamicMark.mp]),
            ],
          ),
        );
    }

    for (var beat = 0; beat < 4; beat++) {
      measure
        ..add(_note('C5', Fraction(beat, 4), NoteType.quarter))
        ..add(_note('E3', Fraction(beat, 4), NoteType.quarter, staff: 2));
    }
    part.measures.add(measure);
  }
}

/// A guitar that waits out the first section, in the clef guitar music is
/// written in: a treble clef with an 8 under it.
void _buildGuitar(Part part) {
  for (var m = 0; m < 4; m++) {
    final measure = _measure(m + 1);
    if (m == 0) {
      measure.attributes
        ..divisions = 4
        ..time = TimeSignature.simple(4, 4)
        ..clefs[1] = Clef.trebleOctaveDown
        ..keys[allStaves] = const KeySignature(fifths: -1);
    }
    if (m == 2) {
      measure.leftBarline = Barline(
        location: BarlineLocation.left,
        style: BarStyle.heavyLight,
        repeat: const Repeat(direction: RepeatDirection.forward),
      );
      measure.rightBarline = Barline(
        style: BarStyle.lightHeavy,
        repeat: const Repeat(direction: RepeatDirection.backward, times: 2),
      );
    }
    if (m == 3) measure.rightBarline = Barline(style: BarStyle.lightHeavy);
    measure.add(Rest.wholeMeasure(measureDuration: Fraction.one));
    part.measures.add(measure);
  }
}

// ------------------------------------------------------------ section two

/// How long a measure of the second section is: six eighths.
final Fraction _sixEight = Fraction(3, 4);

/// The moment [count] eighths into a measure.
Fraction _eighth(int count) => Fraction(count, 8);

/// Measures five and six: two measures in which nobody plays.
///
/// A part writes those as one bar with a `2` over it, and says so at the
/// first of them. The key and the metre change here as well, so the bar has
/// a signature to stand behind — three sharps, the third of which is the one
/// whose place on the staff depends on the clef.
void _addMeasuresFiveAndSix(Part part, {int staves = 1}) {
  final fifth = _measure(5);
  fifth.attributes
    ..time = TimeSignature.simple(6, 8)
    ..keys[allStaves] = const KeySignature(fifths: 3)
    ..measureStyles.add(const MeasureStyle(multipleRest: 2));
  final sixth = _measure(6);
  for (final measure in [fifth, sixth]) {
    for (var staff = 1; staff <= staves; staff++) {
      measure.add(Rest.wholeMeasure(measureDuration: _sixEight, staff: staff));
    }
  }
  part.measures.addAll([fifth, sixth]);
}

/// Measures seven and eight: everybody holds a note under a pause, before a
/// double bar, and then plays one measure twice.
///
/// The double bar and the repeat that opens the measure after it are two
/// signs at one barline. And the pianist's right hand holds its note in two
/// voices, so that one pause is over a stem that goes up and the other under
/// one that goes down: past the end of the stem, not through it.
void _addMeasuresSevenAndEight({
  required Part voice,
  required Part viola,
  required Part piano,
  required Part guitar,
}) {
  Measure pauseBeforeDoubleBar() =>
      _measure(7)..rightBarline = Barline(style: BarStyle.lightLight);
  Measure playedTwice() => _measure(8)
    ..leftBarline = Barline(
      location: BarlineLocation.left,
      style: BarStyle.heavyLight,
      repeat: const Repeat(direction: RepeatDirection.forward),
    )
    ..rightBarline = Barline(
      style: BarStyle.lightHeavy,
      repeat: const Repeat(direction: RepeatDirection.backward, times: 2),
    );
  const over = [Fermata()];
  const under = [Fermata(placement: Placement.below)];
  final secondBeat = _eighth(3);

  voice.measures.addAll([
    pauseBeforeDoubleBar()..add(
      _note('E5', Fraction.zero, NoteType.half, dots: 1, fermatas: over),
    ),
    playedTwice()
      ..add(_note('C#5', Fraction.zero, NoteType.quarter, dots: 1))
      ..add(_note('B4', secondBeat, NoteType.quarter, dots: 1)),
  ]);

  viola.measures.addAll([
    pauseBeforeDoubleBar()..add(
      _note('D4', Fraction.zero, NoteType.half, dots: 1, fermatas: over),
    ),
    playedTwice()..add(_note('E4', Fraction.zero, NoteType.half, dots: 1)),
  ]);

  piano.measures.addAll([
    pauseBeforeDoubleBar()
      ..add(_note('E5', Fraction.zero, NoteType.half, dots: 1, fermatas: over))
      ..add(
        _note(
          'A4',
          Fraction.zero,
          NoteType.half,
          dots: 1,
          voice: 2,
          fermatas: under,
        ),
      )
      ..add(
        _note(
          'A2',
          Fraction.zero,
          NoteType.half,
          dots: 1,
          staff: 2,
          fermatas: under,
        ),
      ),
    playedTwice()
      ..add(_note('C#5', Fraction.zero, NoteType.quarter, dots: 1))
      ..add(_note('E5', secondBeat, NoteType.quarter, dots: 1))
      ..add(_note('A2', Fraction.zero, NoteType.half, dots: 1, staff: 2)),
  ]);

  guitar.measures.addAll([
    pauseBeforeDoubleBar()..add(
      _note('A3', Fraction.zero, NoteType.half, dots: 1, fermatas: over),
    ),
    playedTwice()
      ..add(_note('E4', Fraction.zero, NoteType.quarter, dots: 1))
      ..add(_note('C#4', secondBeat, NoteType.quarter, dots: 1)),
  ]);
}

/// The singer's last three measures: an accidental and a notehead in
/// parentheses, notes at cue size, a dashed slur and a dotted tie, and words
/// at the very end of the piece.
void _addVoiceCases(Part part) {
  // The B was flat until two measures ago, so it is given a natural it does
  // not strictly need, in parentheses.
  final reminded = _note('B4', Fraction.zero, NoteType.quarter, dots: 1)
    ..notes.single.accidental = const Accidental(
      AccidentalType.natural,
      cautionary: true,
      parentheses: true,
    );
  // What the guitar plays next, written small for the singer to find the
  // entry by.
  final ninth = _measure(9)..add(reminded);
  for (final (index, pitch) in const ['C#5', 'D5', 'E5'].indexed) {
    ninth.add(
      _note(pitch, _eighth(3 + index), NoteType.eighth)..size = NoteSize.cue,
    );
  }

  final phraseStart = _note('E5', Fraction.zero, NoteType.quarter);
  final held = _note('C#5', _eighth(3), NoteType.quarter, dots: 1);
  held.notes.single
    ..tie = TieState.start
    ..tied = true;
  final tenth = _measure(10)
    ..add(phraseStart)
    ..add(_note('D5', _eighth(2), NoteType.eighth))
    ..add(held);

  final arrival = _note('C#5', Fraction.zero, NoteType.quarter, dots: 1);
  arrival.notes.single
    ..tie = TieState.stop
    ..tied = true;
  final eleventh = _measure(11)
    ..rightBarline = Barline(style: BarStyle.lightHeavy)
    ..add(arrival)
    // An optional last note: sung if the singer has the breath for it.
    ..add(
      _note('A4', _eighth(3), NoteType.quarter, dots: 1)
        ..notes.single.parentheses = true,
    )
    // Written where the music stops, which is the right-hand edge of the
    // page: the words have to end there, not begin there.
    ..add(
      Direction(
        position: _sixEight,
        placement: Placement.above,
        types: const [WordsDirection('D.S. al Coda', fontStyle: 'italic')],
      ),
    );

  part.measures.addAll([ninth, tenth, eleventh]);
  part.spanners
    // An editor's slur, and a tie the source left to the player.
    ..add(Slur(start: phraseStart, end: held, lineStyle: LineStyle.dashed))
    ..add(
      Tie(
        start: held,
        end: arrival,
        startNoteIndex: 0,
        endNoteIndex: 0,
        lineStyle: LineStyle.dotted,
      ),
    );
}

/// The viola holds a note a measure, which leaves its staff to show where
/// the three sharps go in an alto clef.
void _addViolaCases(Part part) {
  for (final (index, pitch) in const ['E4', 'C#4', 'A3'].indexed) {
    final measure = _measure(9 + index)
      ..add(_note(pitch, Fraction.zero, NoteType.half, dots: 1));
    if (index == 2) measure.rightBarline = Barline(style: BarStyle.lightHeavy);
    part.measures.add(measure);
  }
}

/// The right hand goes up out of the staff, and is written an octave lower
/// under an 8va that stops half way through a measure. It ends on a spread
/// chord.
void _addPianoCases(Part part) {
  final ninth = _measure(9)
    ..add(
      Direction(
        position: Fraction.zero,
        types: const [OctaveShiftDirection(OctaveShiftType.down)],
      ),
    )
    ..add(_note('A2', Fraction.zero, NoteType.half, dots: 1, staff: 2));
  for (final (index, pitch) in const [
    'A5',
    'C#6',
    'E6',
    'A6',
    'E6',
    'C#6',
  ].indexed) {
    ninth.add(_note(pitch, _eighth(index), NoteType.eighth));
  }

  final tenth = _measure(10)
    ..add(
      Direction(
        position: _eighth(3),
        types: const [OctaveShiftDirection(OctaveShiftType.stop)],
      ),
    )
    ..add(_note('E2', Fraction.zero, NoteType.half, dots: 1, staff: 2));
  // The first three are still under the line; the last three are written
  // where they sound.
  for (final (index, pitch) in const [
    'A6',
    'E6',
    'C#6',
    'E5',
    'C#5',
    'A4',
  ].indexed) {
    tenth.add(_note(pitch, _eighth(index), NoteType.eighth));
  }

  // The seventh that leads back to the sign, spread. Its G is not the G
  // sharp of the key, so it has a natural before it, and the wavy line goes
  // before that: the two want the same place down the left of the chord.
  final eleventh = _measure(11)
    ..rightBarline = Barline(style: BarStyle.lightHeavy)
    ..add(
      Chord(
        position: Fraction.zero,
        notes: [
          for (final pitch in const ['A4', 'C#5', 'E5', 'G5'])
            Note(pitch: Pitch.parse(pitch)),
        ],
        rhythm: const RhythmicDuration(NoteType.half, dots: 1),
      )..arpeggiate = true,
    )
    ..add(_note('A2', Fraction.zero, NoteType.half, dots: 1, staff: 2));

  part.measures.addAll([ninth, tenth, eleventh]);
}

/// The guitar's three measures, which are where most of these marks come
/// from.
void _addGuitarCases(Part part) {
  // A sixteenth after a dotted eighth is joined to it by a beam and has a
  // stub of a second one to itself, which has to slope as the beam does.
  final ninth = _measure(9)
    ..add(_note('C#4', Fraction.zero, NoteType.eighth, dots: 1))
    ..add(_note('D4', Fraction(3, 16), NoteType.sixteenth))
    ..add(_note('E4', _eighth(2), NoteType.eighth))
    ..add(_note('C#4', _eighth(3), NoteType.eighth, dots: 1))
    ..add(_note('B3', Fraction(9, 16), NoteType.sixteenth))
    ..add(_note('A3', _eighth(5), NoteType.eighth))
    // A barré, held to the end of the measure: the words, and then a dashed
    // line that says how long, hooked down towards the notes where it stops.
    ..add(
      Direction(
        position: Fraction.zero,
        placement: Placement.above,
        types: const [
          WordsDirection('C II'),
          BracketDirection(BracketType.start, lineStyle: LineStyle.dashed),
        ],
      ),
    )
    ..add(
      Direction(
        position: _sixEight,
        placement: Placement.above,
        types: const [
          BracketDirection(BracketType.stop, lineEnd: LineEnd.down),
        ],
      ),
    );
  // A chord to every beat and a half, over notes much narrower than the
  // symbols are.
  for (final (position, symbol) in [
    (Fraction.zero, 'Amaj7'),
    (_eighth(2), 'F#m7'),
    (_eighth(3), 'Bm7'),
    (_eighth(5), 'E7'),
  ]) {
    ninth.add(Harmony.parseSymbol(symbol, position: position)!);
  }

  // Two voices. The upper one is fingered: which finger stops each note,
  // which plucks it, and which string it is on.
  final open = _note('E4', Fraction.zero, NoteType.quarter);
  open.notes.single
    ..fingering = '0'
    ..string = 1
    ..pluck = 'a';
  final stopped = _note('C#4', _eighth(2), NoteType.eighth);
  stopped.notes.single
    ..fingering = '2'
    ..pluck = 'm';
  final bass = _note('A2', Fraction.zero, NoteType.quarter, dots: 1, voice: 2);
  bass.notes.single
    ..string = 5
    ..pluck = 'p';
  final tenth = _measure(10)
    ..add(Harmony.parseSymbol('N.C.', position: Fraction.zero)!)
    ..add(open)
    ..add(stopped)
    ..add(bass)
    // And then both voices on the same A, which is one notehead with a stem
    // each way and not two side by side.
    ..add(_note('A3', _eighth(3), NoteType.quarter, dots: 1))
    ..add(_note('A3', _eighth(3), NoteType.quarter, dots: 1, voice: 2));

  // The harmonic over the twelfth fret of the first string.
  final harmonic = _note('E4', Fraction.zero, NoteType.half, dots: 1);
  harmonic.notes.single
    ..harmonic = Harmonic.natural
    ..string = 1;
  final eleventh = _measure(11)
    ..rightBarline = Barline(style: BarStyle.lightHeavy)
    ..add(Harmony.parseSymbol('A7', position: Fraction.zero)!)
    ..add(harmonic);

  part.measures.addAll([ninth, tenth, eleventh]);
}
