import 'package:songbird_score/songbird_score.dart';
import 'package:test/test.dart';

void main() {
  group('the hairpins of a part', () {
    Direction wedge(
      WedgeType type, {
      required Fraction at,
      Placement? placement,
      int number = 1,
      int staff = 1,
    }) => Direction(
      position: at,
      staff: staff,
      placement: placement,
      types: [WedgeDirection(type, number: number)],
    );

    Part partOf(List<List<Direction>> measures) =>
        Part(id: 'P1', name: 'Flute')
          ..measures.addAll([
            for (final (index, directions) in measures.indexed)
              Measure(number: '${index + 1}')
                ..add(
                  Chord(
                    position: Fraction.zero,
                    rhythm: const RhythmicDuration(NoteType.whole),
                    notes: [Note(pitch: Pitch.parse('C5'))],
                  ),
                )
                ..events.addAll(directions),
          ]);

    test('are each paired with the end written after them, '
        'whichever side of the staff that is on', () {
      // The end of a hairpin need not say which side it is on, and is then
      // read as under the staff: it is the end of the one over it all the
      // same.
      final start = wedge(
        WedgeType.crescendo,
        at: Fraction.zero,
        placement: Placement.above,
      );
      final stop = wedge(WedgeType.stop, at: Fraction(1, 2));
      final spans = DirectionSpans(
        partOf([
          [start],
          [stop],
        ]),
      );

      final span = spans.all.single;
      expect(span.start, same(start));
      expect(span.stop, same(stop));
      expect(span.startMeasure, 0);
      expect(span.endMeasure, 1);
      expect(span.endPosition, Fraction(1, 2));
      expect(spans.openedBy(start, start.types.single), same(span));
      expect(spans.onlyCloses(stop), isTrue);
      expect(spans.onlyCloses(start), isFalse);
      expect(span.octavesWrittenBelowSounding, 0);
    });

    test('that run at once are told apart by their numbers', () {
      final first = wedge(WedgeType.crescendo, at: Fraction.zero);
      final second = wedge(
        WedgeType.diminuendo,
        at: Fraction(1, 4),
        number: 2,
      );
      final spans = DirectionSpans(
        partOf([
          [
            first,
            second,
            wedge(WedgeType.stop, at: Fraction(1, 2)),
            wedge(WedgeType.stop, at: Fraction(3, 4), number: 2),
          ],
        ]),
      );

      expect(
        spans.openedBy(first, first.types.single)!.endPosition,
        Fraction(1, 2),
      );
      expect(
        spans.openedBy(second, second.types.single)!.endPosition,
        Fraction(3, 4),
      );
    });

    test('end with the measure before when the end is written '
        'at the head of a measure', () {
      final start = wedge(WedgeType.diminuendo, at: Fraction.zero);
      final spans = DirectionSpans(
        partOf([
          [start],
          [wedge(WedgeType.stop, at: Fraction.zero)],
        ]),
      );

      final span = spans.all.single;
      expect(span.endMeasure, 0);
      expect(span.endPosition, isNull);
    });

    test('have no end when the file gives none', () {
      final start = wedge(WedgeType.crescendo, at: Fraction.zero);
      final spans = DirectionSpans(
        partOf([
          [start],
          [],
        ]),
      );

      final span = spans.all.single;
      expect(span.stop, isNull);
      expect(span.endMeasure, isNull);
    });
  });
}
