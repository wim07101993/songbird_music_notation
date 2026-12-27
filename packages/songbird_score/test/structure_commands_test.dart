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

  group('deleting a note', () {
    Chord quarter(int beat, String pitch) => Chord(
      position: Fraction(beat, 4),
      rhythm: const RhythmicDuration(NoteType.quarter),
      notes: [Note(pitch: Pitch.parse(pitch))],
    );

    /// E, F, G and A in one measure, the G joined to the A by [joining].
    ({ScoreEditor editor, Part part, Measure measure, Chord g, Chord a})
    fourQuarters(Spanner Function(Chord g, Chord a) joining) {
      final g = quarter(2, 'G4');
      final a = quarter(3, 'A4');
      final measure = Measure(
        number: '1',
        events: [quarter(0, 'E4'), quarter(1, 'F4'), g, a],
      );
      final part = Part(id: 'P1', name: 'Flute', measures: [measure])
        ..spanners.add(joining(g, a));
      return (
        editor: ScoreEditor(Score(parts: [part])),
        part: part,
        measure: measure,
        g: g,
        a: a,
      );
    }

    for (final (name, joining) in <(String, Spanner Function(Chord, Chord))>[
      ('slur', (g, a) => Slur(start: g, end: a)),
      (
        'hammer-on',
        (g, a) => HammerOn(
          start: g,
          end: a,
          startNoteIndex: 0,
          endNoteIndex: 0,
        ),
      ),
      (
        'pull-off',
        (g, a) => PullOff(
          start: g,
          end: a,
          startNoteIndex: 0,
          endNoteIndex: 0,
        ),
      ),
    ]) {
      test('takes the $name it began with it, and undo brings both back', () {
        final (:editor, :part, :measure, :g, a: _) = fourQuarters(joining);
        final spanner = part.spanners.single;
        editor.execute(ReplaceWithRestCommand(measure: measure, events: [g]));
        expect(part.spanners, isEmpty);
        editor.undo();
        expect(part.spanners, [spanner]);
      });

      test('takes the $name that ended on it as well', () {
        final (:editor, :part, :measure, g: _, :a) = fourQuarters(joining);
        editor.execute(DeleteEventsCommand(measure: measure, events: [a]));
        expect(part.spanners, isEmpty);
        editor.undo();
        expect(part.spanners, hasLength(1));
      });
    }

    test('unties the note it was tied to, and undo ties them again', () {
      final (:editor, :part, :measure, :g, :a) = fourQuarters((g, a) {
        g.notes.single
          ..tie = TieState.start
          ..tied = true;
        a.notes.single
          ..pitch = Pitch.parse('G4')
          ..tie = TieState.stop
          ..tied = true;
        return Tie(start: g, end: a, startNoteIndex: 0, endNoteIndex: 0);
      });
      editor.execute(ReplaceWithRestCommand(measure: measure, events: [g]));
      expect(part.spanners, isEmpty);
      expect(a.notes.single.tie, TieState.none);
      expect(a.notes.single.tied, isFalse);

      editor.undo();
      expect(part.spanners, hasLength(1));
      expect(a.notes.single.tie, TieState.stop);
      expect(a.notes.single.tied, isTrue);
    });

    test('leaves a note that was tied on both sides tied on the other', () {
      final e = quarter(0, 'G4')
        ..notes.single.tie = TieState.start
        ..notes.single.tied = true;
      final f = quarter(1, 'G4')
        ..notes.single.tie = TieState.stopStart
        ..notes.single.tied = true;
      final g = quarter(2, 'G4')
        ..notes.single.tie = TieState.stop
        ..notes.single.tied = true;
      final measure = Measure(number: '1', events: [e, f, g]);
      final part = Part(id: 'P1', name: 'Flute', measures: [measure])
        ..spanners.addAll([
          Tie(start: e, end: f, startNoteIndex: 0, endNoteIndex: 0),
          Tie(start: f, end: g, startNoteIndex: 0, endNoteIndex: 0),
        ]);
      ScoreEditor(
        Score(parts: [part]),
      ).execute(DeleteEventsCommand(measure: measure, events: [e]));
      expect(part.spanners, hasLength(1));
      expect(f.notes.single.tie, TieState.start);
      expect(f.notes.single.tied, isTrue);
    });

    test('keeps the bracket of a triplet over the rest it leaves', () {
      Chord tripletEighth(int twelfth, String pitch) => Chord(
        position: Fraction(twelfth, 12),
        rhythm: const RhythmicDuration(
          NoteType.eighth,
          timeModification: TimeModification.triplet,
        ),
        notes: [Note(pitch: Pitch.parse(pitch))],
      );
      final first = tripletEighth(0, 'C5');
      final last = tripletEighth(2, 'E5');
      final measure = Measure(
        number: '1',
        events: [first, tripletEighth(1, 'D5'), last],
      );
      final tuplet = Tuplet(start: first, end: last);
      final part = Part(id: 'P1', name: 'Flute', measures: [measure])
        ..spanners.add(tuplet);
      final editor = ScoreEditor(Score(parts: [part]))
        ..execute(ReplaceWithRestCommand(measure: measure, events: [first]));
      expect(part.spanners, [tuplet]);
      expect(tuplet.start, isA<Rest>());
      expect(tuplet.start.position, Fraction.zero);
      expect(measure.events, contains(tuplet.start));

      editor.undo();
      expect(tuplet.start, first);
    });

    test('of a run of grace notes leaves no rest on the note they lead to, '
        'and undo puts it back in its place in the run', () {
      Chord grace(String pitch) => Chord(
        position: Fraction.zero,
        rhythm: const RhythmicDuration(NoteType.eighth),
        notes: [Note(pitch: Pitch.parse(pitch))],
        grace: const GraceInfo(),
      );
      final first = grace('C5');
      final whole = Chord(
        position: Fraction.zero,
        rhythm: const RhythmicDuration(NoteType.whole),
        notes: [Note(pitch: Pitch.parse('F5'))],
      );
      final measure = Measure(
        number: '1',
        events: [first, grace('D5'), grace('E5'), whole],
      );
      final editor = ScoreEditor(
        Score(
          parts: [
            Part(id: 'P1', name: 'Flute', measures: [measure]),
          ],
        ),
      )..execute(ReplaceWithRestCommand(measure: measure, events: [first]));
      expect(measure.events.whereType<Rest>(), isEmpty);

      editor.undo();
      expect(
        [
          for (final chord in measure.eventsInOrder.whereType<Chord>())
            '${chord.notes.single.pitch}',
        ],
        ['C5', 'D5', 'E5', 'F5'],
      );
    });

    test('puts a rest where the note stood among what is written at its '
        'moment, and undo the note', () {
      // A tempo mark, a rehearsal mark and a note at the start of a measure
      // are told apart by nothing but the order they are kept in.
      final tempo = Direction(
        position: Fraction.zero,
        types: const [WordsDirection('Allegro')],
      );
      final letter = Direction(
        position: Fraction.zero,
        types: const [RehearsalDirection('A')],
      );
      final note = quarter(0, 'C5');
      final measure = Measure(number: '1', events: [tempo, note, letter]);
      final editor = ScoreEditor(
        Score(
          parts: [
            Part(id: 'P1', name: 'Flute', measures: [measure]),
          ],
        ),
      )..execute(ReplaceWithRestCommand(measure: measure, events: [note]));
      expect(measure.events[1], isA<Rest>());

      editor.undo();
      expect(measure.events, [tempo, note, letter]);

      editor
        ..execute(DeleteEventsCommand(measure: measure, events: [tempo]))
        ..undo();
      expect(measure.events, [tempo, note, letter]);
    });
  });

  test('deleting a measure takes the slurs and ties of its notes with it, '
      'and undo brings them back', () {
    Chord whole(String pitch) => Chord(
      position: Fraction.zero,
      rhythm: const RhythmicDuration(NoteType.whole),
      notes: [Note(pitch: Pitch.parse(pitch))],
    );
    final first = whole('C5')
      ..notes.single.tie = TieState.start
      ..notes.single.tied = true;
    final second = whole('C5')
      ..notes.single.tie = TieState.stop
      ..notes.single.tied = true;
    final third = whole('D5');
    final part =
        Part(
            id: 'P1',
            name: 'Flute',
            measures: [
              Measure(number: '1', events: [first]),
              Measure(number: '2', events: [second]),
              Measure(number: '3', events: [third]),
            ],
          )
          ..spanners.addAll([
            Tie(start: first, end: second, startNoteIndex: 0, endNoteIndex: 0),
            Slur(start: second, end: third),
          ]);
    final editor = ScoreEditor(Score(parts: [part]))
      ..execute(DeleteMeasuresCommand(index: 1));
    expect(part.spanners, isEmpty);
    expect(first.notes.single.tie, TieState.none);

    editor.undo();
    expect(part.spanners, hasLength(2));
    expect(first.notes.single.tie, TieState.start);
    expect(first.notes.single.tied, isTrue);
  });
}
