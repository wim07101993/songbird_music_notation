import 'package:songbird_score/songbird_score.dart';
import 'package:test/test.dart';

void main() {
  group('the stem of a note under an octave line', () {
    Chord quarter(int beat, String pitch) => Chord(
      position: Fraction(beat, 4),
      rhythm: const RhythmicDuration(NoteType.quarter),
      notes: [Note(pitch: Pitch.parse(pitch))],
    );

    Direction shift(OctaveShiftType type, int beat) => Direction(
      position: Fraction(beat, 4),
      types: [OctaveShiftDirection(type)],
    );

    // Two notes under the line and the same two after it.
    Part partUnder(OctaveShiftType line, String first, String second) {
      final measure = Measure(
        number: '1',
        events: [
          shift(line, 0),
          quarter(0, first),
          quarter(1, second),
          shift(OctaveShiftType.stop, 2),
          quarter(2, first),
          quarter(3, second),
        ],
      );
      return Part(id: 'P1', name: 'Flute')..measures.add(measure);
    }

    List<StemDirection> stemsOf(Part part, {required bool spans}) {
      final measure = part.measures.single;
      Beaming.applyStemDirections(
        measure,
        clef: Clef.treble,
        spans: spans ? DirectionSpans(part) : null,
      );
      return [
        for (final chord in measure.events.whereType<Chord>()) chord.stem,
      ];
    }

    test('is turned by where the note is written, under an 8va', () {
      // G5 and A5 sound above the middle line and are written, an octave
      // lower, below it.
      expect(
        stemsOf(partUnder(OctaveShiftType.down, 'G5', 'A5'), spans: true),
        [
          StemDirection.up,
          StemDirection.up,
          StemDirection.down,
          StemDirection.down,
        ],
      );
    });

    test('and under an 8vb, where it is written an octave higher', () {
      expect(
        stemsOf(partUnder(OctaveShiftType.up, 'G4', 'A4'), spans: true),
        [
          StemDirection.down,
          StemDirection.down,
          StemDirection.up,
          StemDirection.up,
        ],
      );
    });

    test('is turned by where it sounds when the lines are not given', () {
      expect(
        stemsOf(partUnder(OctaveShiftType.down, 'G5', 'A5'), spans: false),
        everyElement(StemDirection.down),
      );
    });
  });

  group('the stems of the one voice to be seen on a staff', () {
    Chord quarter(int beat, String pitch, {int voice = 1}) => Chord(
      position: Fraction(beat, 4),
      rhythm: const RhythmicDuration(NoteType.quarter),
      notes: [Note(pitch: Pitch.parse(pitch))],
      voice: voice,
    );

    List<StemDirection> stemsOfVoice(Measure measure, int voice) {
      Beaming.applyStemDirections(measure, clef: Clef.treble, staff: 1);
      return [
        for (final chord in measure.events.whereType<Chord>())
          if (chord.voice == voice) chord.stem,
      ];
    }

    test('point away from the middle line', () {
      final measure = Measure(
        number: '1',
        events: [quarter(0, 'D5', voice: 5), quarter(1, 'E4', voice: 5)],
      );
      expect(stemsOfVoice(measure, 5), [StemDirection.down, StemDirection.up]);
    });

    test('are not turned by a direction that was given another voice', () {
      // A file gives a direction the voice of the last note read before it,
      // or none, which is read as the first.
      final measure = Measure(
        number: '1',
        events: [
          quarter(0, 'D5', voice: 5),
          quarter(1, 'E4', voice: 5),
          Direction(
            position: Fraction.zero,
            types: const [
              DynamicsDirection([DynamicMark.p]),
            ],
          ),
          Harmony(position: Fraction.zero, root: const Pitch(Step.c, 4)),
        ],
      );
      expect(stemsOfVoice(measure, 5), [StemDirection.down, StemDirection.up]);
    });

    test('are not turned by a voice of hidden notes', () {
      final hidden = quarter(0, 'C4', voice: 2);
      hidden.notes.single.printObject = false;
      final measure = Measure(
        number: '1',
        events: [quarter(0, 'D5'), quarter(1, 'E4'), hidden],
      );
      expect(stemsOfVoice(measure, 1), [StemDirection.down, StemDirection.up]);
    });

    test('all point up once a second voice is printed under it', () {
      final measure = Measure(
        number: '1',
        events: [
          quarter(0, 'D5'),
          quarter(1, 'E4'),
          quarter(0, 'C4', voice: 2),
        ],
      );
      expect(stemsOfVoice(measure, 1), everyElement(StemDirection.up));
      expect(stemsOfVoice(measure, 2), everyElement(StemDirection.down));
    });
  });

  group('a stem that has its direction already', () {
    Chord eighth(int index, String pitch, BeamState beam) => Chord(
      position: Fraction(index, 8),
      rhythm: const RhythmicDuration(NoteType.eighth),
      notes: [Note(pitch: Pitch.parse(pitch))],
      beams: [Beam(level: 1, state: beam)],
    );

    // Four high notes under one beam, the first with its stem up, and a
    // quarter after them that says nothing.
    Measure measure() => Measure(
      number: '1',
      events: [
        eighth(0, 'C6', BeamState.begin)..stem = StemDirection.up,
        eighth(1, 'D6', BeamState.continueBeam),
        eighth(2, 'E6', BeamState.continueBeam),
        eighth(3, 'F6', BeamState.end),
        Chord(
          position: Fraction(1, 2),
          rhythm: const RhythmicDuration(NoteType.quarter),
          notes: [Note(pitch: Pitch.parse('G5'))],
        ),
      ],
    );

    List<StemDirection> stemsOf(Measure measure) => [
      for (final chord in measure.events.whereType<Chord>()) chord.stem,
    ];

    test('keeps it where it is asked to, and its beam goes with it', () {
      final kept = measure();
      Beaming.applyStemDirections(kept, clef: Clef.treble, keepStated: true);
      expect(stemsOf(kept), [
        for (var i = 0; i < 4; i++) StemDirection.up,
        StemDirection.down,
      ]);
    });

    test('is worked out again where it is not', () {
      final worked = measure();
      Beaming.applyStemDirections(worked, clef: Clef.treble);
      expect(stemsOf(worked), everyElement(StemDirection.down));
    });
  });

  group('the beams worked out for a measure', () {
    Chord eighth(int index, String pitch, {int line = 1}) => Chord(
      position: Fraction(index, 8),
      rhythm: const RhythmicDuration(NoteType.eighth),
      notes: [Note(pitch: Pitch.parse(pitch))],
      voice: line,
      staff: line,
    );

    List<String> beamsOf(Measure measure, {required int staff}) => [
      for (final chord in measure.eventsInOrder.whereType<Chord>())
        if (chord.staff == staff)
          chord.beams.map((beam) => beam.state.name).join(),
    ];

    test('are those of each line of each staff on its own', () {
      // Four eighths in each hand. Taken as one line of eight notes, two to
      // a moment, they were beamed across the hands.
      final measure = Measure(
        number: '1',
        events: [
          for (var i = 0; i < 4; i++) eighth(i, 'C5'),
          for (var i = 0; i < 4; i++) eighth(i, 'C3', line: 2),
        ],
      );
      Beaming.applyTo(measure, time: TimeSignature.simple(4, 4));
      expect(beamsOf(measure, staff: 1), ['begin', 'end', 'begin', 'end']);
      expect(beamsOf(measure, staff: 2), ['begin', 'end', 'begin', 'end']);
    });

    test('take the place of the beams that were there', () {
      // An eighth, a quarter and an eighth, beamed over the quarter by
      // whoever wrote them. The rule beams neither eighth.
      final measure = Measure(
        number: '1',
        events: [
          eighth(0, 'C5')
            ..beams = const [Beam(level: 1, state: BeamState.begin)],
          Chord(
            position: Fraction(1, 8),
            rhythm: const RhythmicDuration(NoteType.quarter),
            notes: [Note(pitch: Pitch.parse('D5'))],
          ),
          eighth(3, 'E5')..beams = const [Beam(level: 1, state: BeamState.end)],
        ],
      );
      Beaming.applyTo(measure, time: TimeSignature.simple(4, 4));
      expect(beamsOf(measure, staff: 1), ['', '', '']);
    });

    test('leave the beam of a run of grace notes as it is', () {
      Chord grace(String pitch, BeamState beam) => Chord(
        position: Fraction.zero,
        rhythm: const RhythmicDuration(NoteType.sixteenth),
        notes: [Note(pitch: Pitch.parse(pitch))],
        grace: const GraceInfo(),
        beams: [
          Beam(level: 1, state: beam),
          Beam(level: 2, state: beam),
        ],
      );
      final measure = Measure(
        number: '1',
        events: [
          grace('B4', BeamState.begin),
          grace('C5', BeamState.end),
          eighth(0, 'D5'),
          eighth(1, 'E5'),
        ],
      );
      Beaming.applyTo(measure, time: TimeSignature.simple(4, 4));
      expect(beamsOf(measure, staff: 1), [
        'beginbegin',
        'endend',
        'begin',
        'end',
      ]);
    });
  });
}
