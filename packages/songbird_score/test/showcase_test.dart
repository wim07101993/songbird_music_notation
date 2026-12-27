import 'package:songbird_score/demo.dart';
import 'package:songbird_score/songbird_score.dart';
import 'package:test/test.dart';

/// The showcase is read as a test of the renderer, so it has to be right
/// itself: a case that is wrong in the score proves nothing on the page.
void main() {
  late Score score;

  setUp(() => score = buildShowcaseScore());

  test('every part has every measure', () {
    expect(score.parts.map((part) => part.name), [
      'Voice',
      'Viola',
      'Piano',
      'Guitar',
    ]);
    for (final part in score.parts) {
      expect(part.measures, hasLength(11), reason: part.name);
    }
  });

  test('every voice of the second section fills its measure and no more', () {
    // The first section is older and looser: its triplet is three eighths
    // marked as a triplet where they stood.
    for (final part in score.parts) {
      for (final (index, measure) in part.measures.indexed.skip(4)) {
        final length = part.contextAtMeasure(index).time.measureDuration;
        final filled = <(int, int), Fraction>{};
        for (final event in measure.eventsInOrder) {
          if (event is! Chord && event is! Rest) continue;
          final line = (event.staff, event.voice);
          final end = event.position + event.duration;
          final seen = filled[line];
          // Where one note stops the next begins: no gap, and no overlap.
          if (event is Chord && event.isGrace) continue;
          expect(
            event.position,
            seen ?? Fraction.zero,
            reason: '${part.name}, measure ${index + 1}, voice ${event.voice}',
          );
          filled[line] = end;
        }
        for (final MapEntry(key: line, value: end) in filled.entries) {
          expect(
            end,
            length,
            reason: '${part.name}, measure ${index + 1}, voice ${line.$2}',
          );
        }
      }
    }
  });

  test('the second section is in six-eight and three sharps', () {
    for (final part in score.parts) {
      final context = part.contextAtMeasure(4);
      expect(context.time.beats, 6);
      expect(context.time.beatType, 8);
      expect(context.keyFor(1).fifths, 3);
    }
  });

  test('every line that is opened is closed', () {
    for (final part in score.parts) {
      final open = <(Type, int)>{};
      for (final measure in part.measures) {
        for (final direction in measure.events.whereType<Direction>()) {
          for (final type in direction.types) {
            switch (type) {
              case OctaveShiftDirection(type: OctaveShiftType.stop):
                expect(
                  open.remove((OctaveShiftDirection, type.number)),
                  isTrue,
                );
              case final OctaveShiftDirection shift:
                expect(open.add((OctaveShiftDirection, shift.number)), isTrue);
              case BracketDirection(type: BracketType.stop):
                expect(open.remove((BracketDirection, type.number)), isTrue);
              case BracketDirection(type: BracketType.start):
                expect(open.add((BracketDirection, type.number)), isTrue);
              default:
            }
          }
        }
      }
      expect(open, isEmpty, reason: part.name);
    }
  });

  test('every tie and slur joins two notes of its own part', () {
    for (final part in score.parts) {
      final chords = {
        for (final measure in part.measures)
          ...measure.events.whereType<Chord>(),
      };
      for (final spanner in part.spanners) {
        switch (spanner) {
          case final Slur slur:
            expect(chords, contains(slur.start));
            expect(chords, contains(slur.end));
          case final Tie tie:
            expect(chords, contains(tie.start));
            expect(chords, contains(tie.end));
            expect(
              (tie.start as Chord).notes[tie.startNoteIndex].pitch,
              (tie.end as Chord).notes[tie.endNoteIndex].pitch,
            );
          default:
        }
      }
    }
  });
}
