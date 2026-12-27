import 'package:songbird_score/songbird_score.dart';
import 'package:test/test.dart';

Part _part(String id) => Part(
  id: id,
  name: id,
  measures: [
    Measure(number: '1')..add(
      Chord(
        position: Fraction.zero,
        notes: [Note(pitch: const Pitch(Step.c, 4))],
        rhythm: const RhythmicDuration(NoteType.whole),
      ),
    ),
  ],
);

void main() {
  group('withParts', () {
    late Score score;
    late List<Part> parts;

    setUp(() {
      parts = [
        for (final id in ['A', 'B', 'C', 'D']) _part(id),
      ];
      score = Score(
        parts: parts,
        partGroups: [
          // B and C are bracketed together; D stands alone in a second group.
          PartGroup(number: '1', startPartIndex: 1, endPartIndex: 2),
          PartGroup(number: '2', startPartIndex: 3, endPartIndex: 3),
        ],
      )..metadata.movementTitle = 'Quartet';
    });

    test('keeps the parts themselves, not copies of them', () {
      final filtered = score.withParts([parts[0], parts[2]]);
      expect(filtered.parts, hasLength(2));
      expect(identical(filtered.parts.first, parts[0]), isTrue);
      expect(identical(filtered.parts.last, parts[2]), isTrue);
      // Which is what lets an edit made through a filtered view reach the
      // score it was filtered from.
      final note = filtered.parts.first.measures.first.events
          .whereType<Chord>()
          .first
          .notes
          .first;
      note.pitch = const Pitch(Step.g, 4);
      expect(
        parts[0].measures.first.events
            .whereType<Chord>()
            .first
            .notes
            .first
            .pitch,
        const Pitch(Step.g, 4),
      );
    });

    test('asks for the parts in score order, however they are given', () {
      final filtered = score.withParts([parts[3], parts[1]]);
      expect(filtered.parts.map((p) => p.id), ['B', 'D']);
    });

    test('keeps the metadata, so the title still prints', () {
      expect(score.withParts([parts[0]]).metadata.movementTitle, 'Quartet');
    });

    test('moves a group onto the parts that survive', () {
      // A is dropped, so B and C shift down one and their bracket has to
      // follow them or it will be drawn around the wrong staves.
      final filtered = score.withParts([parts[1], parts[2], parts[3]]);
      final group = filtered.partGroups.first;
      expect(group.startPartIndex, 0);
      expect(group.endPartIndex, 1);
    });

    test('shrinks a group to the members it has left', () {
      final filtered = score.withParts([parts[0], parts[2], parts[3]]);
      final group = filtered.partGroups.firstWhere((g) => g.number == '1');
      expect(group.startPartIndex, 1);
      expect(group.endPartIndex, 1);
    });

    test('drops a group with nothing left in it', () {
      final filtered = score.withParts([parts[0], parts[1], parts[2]]);
      expect(filtered.partGroups.map((g) => g.number), ['1']);
    });

    test('an empty selection is a score with no parts', () {
      expect(score.withParts(const []).parts, isEmpty);
      expect(score.withParts(const []).partGroups, isEmpty);
    });
  });

  group('a copy of a score', () {
    Chord quarter(int beat, String pitch) => Chord(
      position: Fraction(beat, 4),
      rhythm: const RhythmicDuration(NoteType.quarter),
      notes: [Note(pitch: Pitch.parse(pitch))],
    );

    late Part part;
    late Score copy;

    setUp(() {
      final first = [
        quarter(0, 'C4'),
        quarter(1, 'D4'),
        quarter(2, 'E4'),
        quarter(3, 'F4'),
      ];
      final second = [quarter(0, 'F4'), quarter(1, 'G4')];
      part = Part(
        id: 'P1',
        name: 'Guitar',
        measures: [
          Measure(number: '1', events: first),
          Measure(number: '2', events: second),
        ],
        spanners: [
          Slur(
            start: first[0],
            end: first[2],
            number: 2,
            orientation: LineOrientation.under,
            lineStyle: LineStyle.dashed,
          ),
          Tie(
            start: first[3],
            end: second[0],
            startNoteIndex: 0,
            endNoteIndex: 0,
            placement: Placement.above,
          ),
          HammerOn(
            start: first[1],
            end: first[2],
            startNoteIndex: 0,
            endNoteIndex: 0,
            text: 'H',
          ),
          PullOff(
            start: second[1],
            end: second[0],
            startNoteIndex: 0,
            endNoteIndex: 0,
          ),
          Tuplet(
            start: first[0],
            end: first[2],
            bracket: true,
            showNumber: false,
          ),
        ],
      );
      copy = Score(parts: [part]).copy();
    });

    /// Each line of [part] as its kind and the places of its two ends:
    /// measure, then event.
    List<String> linesOf(Part part) {
      String place(MusicalEvent event) {
        for (final (index, measure) in part.measures.indexed) {
          final at = measure.events.indexWhere((e) => identical(e, event));
          if (at >= 0) return '$index.$at';
        }
        return 'nowhere';
      }

      return [
        for (final spanner in part.spanners)
          [
            spanner.runtimeType,
            place(spanner.start),
            'to',
            place(spanner.end),
          ].join(' '),
      ];
    }

    test('has the lines of the score, between notes of its own', () {
      // They were left behind, and with them every slur, tie and bracket.
      expect(linesOf(copy.parts.single), [
        'Slur 0.0 to 0.2',
        'Tie 0.3 to 1.0',
        'HammerOn 0.1 to 0.2',
        'PullOff 1.1 to 1.0',
        'Tuplet 0.0 to 0.2',
      ]);
      expect(linesOf(copy.parts.single), linesOf(part));
    });

    test('has them drawn as the score has them', () {
      final lines = copy.parts.single.spanners;
      final slur = lines.whereType<Slur>().single;
      expect(
        (slur.number, slur.orientation, slur.lineStyle),
        (
          2,
          LineOrientation.under,
          LineStyle.dashed,
        ),
      );
      expect(lines.whereType<Tie>().single.placement, Placement.above);
      expect(lines.whereType<HammerOn>().single.text, 'H');
      final tuplet = lines.whereType<Tuplet>().single;
      expect((tuplet.bracket, tuplet.showNumber), (true, false));
    });

    test('keeps its lines when the score loses its own', () {
      part.spanners.clear();
      expect(copy.parts.single.spanners, hasLength(5));
    });
  });
}
