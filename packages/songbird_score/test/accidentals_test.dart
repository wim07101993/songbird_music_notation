import 'package:songbird_score/songbird_score.dart';
import 'package:test/test.dart';

Chord _quarter(int beat, String pitch) => Chord(
  position: Fraction(beat, 4),
  rhythm: const RhythmicDuration(NoteType.quarter),
  notes: [Note(pitch: Pitch.parse(pitch))],
);

Direction _octaveShiftDirection(OctaveShiftType type, int beat) => Direction(
  position: Fraction(beat, 4),
  types: [OctaveShiftDirection(type)],
);

Part _partOf(List<MusicalEvent> events) {
  final measure = Measure(number: '1', events: events);
  measure.attributes
    ..time = TimeSignature.simple(4, 4)
    ..clefs[1] = Clef.treble
    ..keys[allStaves] = KeySignature.cMajor;
  return Part(id: 'P1', name: 'Flute')..measures.add(measure);
}

List<AccidentalType?> _derivedIn(Part part, {required bool spans}) {
  final measure = part.measures.single;
  AccidentalResolver.applyTo(
    measure,
    context: part.contextAtMeasure(0),
    spans: spans ? DirectionSpans(part) : null,
  );
  return [
    for (final chord in measure.eventsInOrder.whereType<Chord>())
      chord.notes.single.accidental?.type,
  ];
}

void main() {
  group('the accidentals derived under an octave line', () {
    // F sharp, then under an 8va an F natural and an F sharp that sound an
    // octave higher, then F natural again. All four stand on the top line.
    Part fourOnOneLine() => _partOf([
      _quarter(0, 'F#5'),
      _octaveShiftDirection(OctaveShiftType.down, 1),
      _quarter(1, 'F6'),
      _quarter(2, 'F#6'),
      _octaveShiftDirection(OctaveShiftType.stop, 3),
      _quarter(3, 'F5'),
    ]);

    test('follow the line of the staff a note is written on', () {
      expect(_derivedIn(fourOnOneLine(), spans: true), [
        AccidentalType.sharp,
        AccidentalType.natural,
        AccidentalType.sharp,
        AccidentalType.natural,
      ]);
    });

    test('follow where the notes sound when the lines are not given', () {
      // Read as four notes in two octaves, the sharps of one octave say
      // nothing about the other.
      expect(_derivedIn(fourOnOneLine(), spans: false), [
        AccidentalType.sharp,
        null,
        AccidentalType.sharp,
        AccidentalType.natural,
      ]);
    });

    test('add nothing to a note the line above it already altered', () {
      // The sharp is stated once, on the written line; the note under the
      // 8va stands on that same line and the source printed nothing there.
      final part = _partOf([
        _quarter(0, 'F#5')
          ..notes.single.accidental = const Accidental(AccidentalType.sharp),
        _octaveShiftDirection(OctaveShiftType.down, 1),
        _quarter(1, 'F#6'),
      ]);
      expect(_derivedIn(part, spans: true), [AccidentalType.sharp, null]);
    });
  });

  group('the accidental of a note that continues a tie', () {
    test('is left out when the note ties on to the next as well', () {
      final ending = _quarter(0, 'F#4')..notes.single.tie = TieState.stop;
      final passing = _quarter(1, 'G#4')..notes.single.tie = TieState.stopStart;
      final part = _partOf([ending, passing]);
      expect(_derivedIn(part, spans: false), [null, null]);
    });

    test('is printed on the same pitch struck again after it', () {
      // The held F sharp prints nothing, so the measure has not been told
      // that its F is sharp when the next one is struck.
      final held = _quarter(0, 'F#4')..notes.single.tie = TieState.stop;
      final part = _partOf([held, _quarter(1, 'F#4'), _quarter(2, 'F#4')]);
      expect(_derivedIn(part, spans: false), [
        null,
        AccidentalType.sharp,
        null,
      ]);
    });
  });
}
