import 'package:songbird_score/songbird_score.dart';
import 'package:test/test.dart';

void main() {
  group('a copy of a note', () {
    test('is written as the note it was copied from', () {
      // Copying is how a measure is pasted and how an edit is undone. What a
      // copy leaves behind is lost the first time either happens.
      final note = Note(
        pitch: Pitch.parse('C#4'),
        accidental: const Accidental(
          AccidentalType.sharp,
          cautionary: true,
          parentheses: true,
        ),
        string: 5,
        fret: 4,
        fingering: '3',
        pluck: 'p',
        harmonic: Harmonic.artificial,
        parentheses: true,
        printObject: false,
        printSpacing: false,
      );
      final copy = note.copy();

      expect(copy, isNot(same(note)));
      expect(copy.pitch, note.pitch);
      expect(copy.accidental!.parentheses, isTrue);
      expect(copy.string, 5);
      expect(copy.fret, 4);
      expect(copy.fingering, '3');
      expect(copy.pluck, 'p');
      expect(copy.harmonic, Harmonic.artificial);
      expect(copy.parentheses, isTrue);
      expect(copy.printObject, isFalse);
      expect(copy.printSpacing, isFalse);
    });

    test('is plain where the note was plain', () {
      final copy = Note(pitch: Pitch.parse('C4')).copy();
      expect(copy.fingering, isNull);
      expect(copy.pluck, isNull);
      expect(copy.harmonic, isNull);
      expect(copy.parentheses, isFalse);
      expect(copy.printObject, isTrue);
      expect(copy.printSpacing, isTrue);
    });
  });

  group('a chord', () {
    Chord chordOf({bool cue = false, NoteSize size = NoteSize.full}) => Chord(
      position: Fraction.zero,
      rhythm: const RhythmicDuration(NoteType.quarter),
      notes: [Note(pitch: Pitch.parse('C4'), fingering: '1')],
      cue: cue,
      size: size,
    );

    test('is cue sized when either the file or its type says so', () {
      expect(chordOf().isCueSized, isFalse);
      expect(chordOf(cue: true).isCueSized, isTrue);
      expect(chordOf(size: NoteSize.cue).isCueSized, isTrue);
      expect(chordOf(size: NoteSize.graceCue).isCueSized, isTrue);
      // Larger than usual is not small.
      expect(chordOf(size: NoteSize.large).isCueSized, isFalse);
    });

    test('keeps its size and the marks of its notes when it is copied', () {
      final copy = chordOf(size: NoteSize.cue).copy();
      expect(copy.size, NoteSize.cue);
      expect(copy.notes.single.fingering, '1');
    });
  });

  test('a copy of a hidden rest is still hidden', () {
    final rest = Rest(
      position: Fraction.zero,
      rhythm: const RhythmicDuration(NoteType.quarter),
      printObject: false,
      printSpacing: false,
    );
    final copy = rest.copy();
    expect(copy.printObject, isFalse);
    expect(copy.printSpacing, isFalse);
  });

  group('a direction the file gives no side', () {
    Direction directionOf(DirectionType type) =>
        Direction(position: Fraction.zero, types: [type]);

    test('goes over the staff when it opens an 8va', () {
      // The line is written on the side the notes were moved away from.
      expect(
        directionOf(
          const OctaveShiftDirection(OctaveShiftType.down),
        ).placement,
        Placement.above,
      );
    });

    test('goes under the staff when it opens an 8vb', () {
      expect(
        directionOf(const OctaveShiftDirection(OctaveShiftType.up)).placement,
        Placement.below,
      );
    });

    test('keeps the side it was given', () {
      expect(
        Direction(
          position: Fraction.zero,
          placement: Placement.below,
          types: const [OctaveShiftDirection(OctaveShiftType.down)],
        ).placement,
        Placement.below,
      );
    });
  });
}
