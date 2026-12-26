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
      expect(copy.bends, isEmpty);
      expect(copy.tap, isNull);
      expect(copy.parentheses, isFalse);
      expect(copy.printObject, isTrue);
      expect(copy.printSpacing, isTrue);
    });

    test('is played the way the note was', () {
      // No one note is played in all of these ways. A copy does not ask.
      const release = Bend(semitones: -2, release: true);
      const hole = Hole(openness: Openness.half, closedHalf: ClosedHalf.left);
      const arrow = Arrow(direction: ArrowDirection.up, headOnly: true);
      const mute = HarmonMute(openness: Openness.closed);
      const tap = Tap(text: 'T', hand: Hand.right);
      const other = OtherTechnical(text: 'vib.');
      final note = Note(
        pitch: Pitch.parse('E4'),
        bends: const [Bend(semitones: 2), release],
        hole: hole,
        arrow: arrow,
        handbell: HandbellTechnique.martellato,
        harmonMute: mute,
        tap: tap,
        otherTechnical: other,
      );
      final copy = note.copy();

      expect(copy.bends.map((bend) => bend.semitones), [2, -2]);
      expect(copy.bends.last, same(release));
      expect(copy.hole, same(hole));
      expect(copy.arrow, same(arrow));
      expect(copy.handbell, HandbellTechnique.martellato);
      expect(copy.harmonMute, same(mute));
      expect(copy.tap, same(tap));
      expect(copy.otherTechnical, same(other));

      // The bends of the copy are its own to add to.
      copy.bends.add(const Bend(semitones: 1));
      expect(note.bends, hasLength(2));
    });
  });

  group('a lyric of several syllables on one note', () {
    Lyric lyric({String? elision}) => Lyric(
      text: 'ri',
      syllabic: Syllabic.end,
      elision: elision,
      joinedSyllables: [
        JoinedSyllable(text: 'o', syllabic: Syllabic.begin),
      ],
    );

    test('is printed with the sign that joins them', () {
      expect(lyric(elision: '_').printedText, 'ri_o');
    });

    test('is printed with an undertie where no sign is named', () {
      expect(lyric().printedText, 'ri\u203Fo');
      expect(lyric(elision: '').printedText, 'ri\u203Fo');
    });

    test('is printed with each of its signs where there are more', () {
      final three = Lyric(
        text: 'a',
        elision: '_',
        joinedSyllables: [
          JoinedSyllable(text: 'e', elision: '-'),
          JoinedSyllable(text: 'i'),
        ],
      );
      expect(three.printedText, 'a_e-i');
    });

    test('is followed by a hyphen when its last syllable begins a word', () {
      // The first ends one word and the second begins the next, which goes
      // on under the note after this one.
      expect(lyric().syllabic, Syllabic.end);
      expect(lyric().syllabicOfLastSyllable, Syllabic.begin);
    });

    test('keeps them all when it is copied, as syllables of its own', () {
      final original = lyric(elision: '_');
      final copy = original.copy();
      expect(copy.printedText, 'ri_o');
      copy.joinedSyllables.single.text = 'a';
      expect(original.printedText, 'ri_o');
    });
  });

  test('a lyric of one syllable is printed as that syllable', () {
    final lyric = Lyric(text: 'la', syllabic: Syllabic.middle);
    expect(lyric.printedText, 'la');
    expect(lyric.syllabicOfLastSyllable, Syllabic.middle);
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
