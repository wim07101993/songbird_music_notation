import 'package:songbird_score/songbird_score.dart';
import 'package:test/test.dart';

Chord _sixteenth(int index, String pitch, {int voice = 1}) => Chord(
  position: Fraction(index, 16),
  rhythm: const RhythmicDuration(NoteType.sixteenth),
  notes: [Note(pitch: Pitch.parse(pitch))],
  voice: voice,
);

Chord _quarter(String pitch, {int voice = 1, int staff = 1}) => Chord(
  position: Fraction.zero,
  rhythm: const RhythmicDuration(NoteType.quarter),
  notes: [Note(pitch: Pitch.parse(pitch))],
  voice: voice,
  staff: staff,
);

void main() {
  group('the order of the events of a measure', () {
    test('keeps grace notes before one note as they were added, '
        'in a measure of many events', () {
      // Two voices of sixteen sixteenths, and five grace notes before the
      // ninth of the upper one: thirty-seven events, which is more than a
      // sort keeps in order by itself.
      final measure = Measure(number: '1');
      for (var i = 0; i < 16; i++) {
        if (i == 8) {
          for (final pitch in const ['C5', 'D5', 'E5', 'F5', 'G5']) {
            measure.add(
              _sixteenth(i, pitch)..grace = const GraceInfo(slash: true),
            );
          }
        }
        measure.add(_sixteenth(i, 'A4'));
      }
      for (var i = 0; i < 16; i++) {
        measure.add(_sixteenth(i, 'C4', voice: 2));
      }
      expect(measure.events, hasLength(37));

      final graces = [
        for (final event in measure.eventsInOrder)
          if (event is Chord && event.isGrace)
            event.notes.single.pitch!.step.name,
      ];
      expect(graces, ['C', 'D', 'E', 'F', 'G']);
      // And the note they lead to still comes after all of them.
      final atTheHalf = measure.eventsInOrder
          .where((e) => e.position == Fraction(1, 2) && e.voice == 1)
          .toList();
      expect((atTheHalf.last as Chord).isGrace, isFalse);
    });
  });

  group('the voices printed on a staff', () {
    test('are those with a note or a rest to see there', () {
      final measure = Measure(
        number: '1',
        events: [
          _quarter('E4', voice: 2),
          Rest(
            position: Fraction(1, 4),
            rhythm: const RhythmicDuration(NoteType.quarter),
          ),
          _quarter('C3', voice: 5, staff: 2),
        ],
      );
      expect(measure.printedVoicesOn(1), [1, 2]);
      expect(measure.printedVoicesOn(2), [5]);
    });

    test('leave out a voice whose notes and rests are all hidden', () {
      final hidden = _quarter('C4', voice: 2);
      hidden.notes.single.printObject = false;
      final measure = Measure(
        number: '1',
        events: [
          _quarter('E4'),
          hidden,
          Rest(
            position: Fraction(1, 4),
            rhythm: const RhythmicDuration(NoteType.quarter),
            voice: 3,
            printObject: false,
          ),
        ],
      );
      expect(measure.printedVoicesOn(1), [1]);
    });

    test('leave out the voice a direction or a chord symbol was given', () {
      final measure = Measure(
        number: '1',
        events: [
          _quarter('E4', voice: 5),
          Direction(
            position: Fraction.zero,
            types: const [
              DynamicsDirection([DynamicMark.p]),
            ],
          ),
          Harmony(position: Fraction.zero, root: const Pitch(Step.c, 4)),
        ],
      );
      expect(measure.printedVoicesOn(1), [5]);
    });
  });
}
