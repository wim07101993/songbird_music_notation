import 'package:songbird_score/demo.dart';
import 'package:songbird_score/songbird_score.dart';
import 'package:test/test.dart';

/// The orchestral score is what the library is timed and tried out on, and a
/// file written from it is read back by other programs: what it says of its
/// own notes has to hold.
void main() {
  test('a note of the orchestral score says of each tie it has '
      'that it has it', () {
    final score = buildOrchestralScore(measures: 24);
    var heldOnBothSides = 0;
    for (final part in score.parts) {
      final begun = Set<Note>.identity();
      final ended = Set<Note>.identity();
      for (final tie in part.spanners.whereType<Tie>()) {
        begun.add((tie.start as Chord).notes[tie.startNoteIndex]);
        ended.add((tie.end as Chord).notes[tie.endNoteIndex]);
      }
      for (final measure in part.measures) {
        for (final chord in measure.events.whereType<Chord>()) {
          for (final note in chord.notes) {
            final expected = switch ((
              ended.contains(note),
              begun.contains(note),
            )) {
              (true, true) => TieState.stopStart,
              (true, false) => TieState.stop,
              (false, true) => TieState.start,
              (false, false) => TieState.none,
            };
            expect(note.tie, expected, reason: '${part.name} $chord');
            if (expected == TieState.stopStart) heldOnBothSides++;
          }
        }
      }
    }
    // Or the score has no pitch three times in a row, and proves nothing.
    expect(heldOnBothSides, isPositive);
  });
}
