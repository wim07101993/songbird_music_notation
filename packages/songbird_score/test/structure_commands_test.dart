import 'package:songbird_score/songbird_score.dart';
import 'package:test/test.dart';

void main() {
  group('changing the length of a rest that fills its measure', () {
    late Rest rest;
    late ScoreEditor editor;

    setUp(() {
      rest = Rest.wholeMeasure(measureDuration: Fraction(3, 4));
      final measure = Measure(number: '1')..add(rest);
      editor = ScoreEditor(
        Score(
          parts: [
            Part(id: 'P1', name: 'Flute', measures: [measure]),
          ],
        ),
      );
    });

    test('makes it a rest of that length', () {
      editor.execute(
        SetDurationCommand(
          event: rest,
          rhythm: const RhythmicDuration(NoteType.quarter),
        ),
      );
      expect(rest.isMeasureRest, isFalse);
      expect(rest.duration, Fraction(1, 4));
    });

    test('and undone, it fills the measure again', () {
      editor.execute(
        SetDurationCommand(
          event: rest,
          rhythm: const RhythmicDuration(NoteType.quarter),
        ),
      );
      editor.undo();
      // Not a whole rest of four quarters in a measure of three.
      expect(rest.isMeasureRest, isTrue);
      expect(rest.duration, Fraction(3, 4));

      editor.redo();
      expect(rest.isMeasureRest, isFalse);
      editor.undo();
      expect(rest.isMeasureRest, isTrue);
    });
  });
}
