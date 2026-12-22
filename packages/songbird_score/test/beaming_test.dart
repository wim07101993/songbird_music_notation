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
}
