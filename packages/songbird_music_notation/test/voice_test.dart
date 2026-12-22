import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songbird_music_notation/songbird_music_notation.dart';
import 'package:songbird_score/songbird_score.dart';

import 'support/showcase.dart';

/// What happens when several voices share one staff.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadShowcase);

  test('the beams of two voices are stacked, not laid on each other', () {
    // A condensed staff carries a beamed run in each voice. Each was left the
    // same distance above its own notes, so two runs a third apart came out
    // with their beams touching and their stems on the same line.
    final part = Part(id: 'P1', name: 'Ensemble');
    final measure = Measure(number: '1');
    measure.attributes
      ..time = TimeSignature.simple(2, 4)
      ..clefs[1] = Clef.treble;
    for (var voice = 1; voice <= 2; voice++) {
      for (var i = 0; i < 4; i++) {
        measure.add(
          Chord(
            position: Fraction(i, 16),
            rhythm: const RhythmicDuration(NoteType.sixteenth),
            voice: voice,
            stem: StemDirection.up,
            notes: [Note(pitch: Pitch.parse(voice == 1 ? 'E5' : 'C5'))],
            beams: [
              for (var level = 1; level <= 2; level++)
                Beam(
                  level: level,
                  state: switch (i) {
                    0 => BeamState.begin,
                    3 => BeamState.end,
                    _ => BeamState.continueBeam,
                  },
                ),
            ],
          ),
        );
      }
    }
    part.measures.add(measure);

    final built = LayoutEngine(
      font: font,
    ).layout(Score(parts: [part]), width: 60);
    final staff = built.systems.single.staves.single;
    final beams = staff.elements.whereType<BeamElement>().toList();
    expect(beams, hasLength(4));
    final upper = beams
        .where((beam) => (beam.owner! as Chord).voice == 1)
        .toList();
    final lower = beams
        .where((beam) => (beam.owner! as Chord).voice == 2)
        .toList();
    final above = upper
        .map((beam) => beam.bounds)
        .reduce((a, b) => a.expandToInclude(b));
    final below = lower
        .map((beam) => beam.bounds)
        .reduce((a, b) => a.expandToInclude(b));
    expect(
      above.overlaps(below),
      isFalse,
      reason: 'the two stacks of beams were drawn into each other',
    );

    // And each voice's beam is still clear of the other's noteheads.
    for (final beam in beams) {
      for (final element in staff.elements) {
        if (element.role != ElementRole.notehead) continue;
        expect(
          beam.bounds.deflate(0.05).overlaps(element.bounds),
          isFalse,
          reason: 'a beam was drawn across a notehead',
        );
      }
    }
  });

  test('the rests of two voices are not written on top of each other', () {
    // A condensed score puts three or four voices on a staff, and they rest
    // together often. Each in turn steps below what is already written —
    // including the notes the other voices are playing at that moment.
    final part = Part(id: 'P1', name: 'Ensemble');
    final measure = Measure(number: '1');
    measure.attributes
      ..time = TimeSignature.simple(4, 4)
      ..clefs[1] = Clef.treble;
    measure.add(
      Chord(
        position: Fraction.zero,
        rhythm: const RhythmicDuration(NoteType.quarter),
        stem: StemDirection.up,
        notes: [Note(pitch: Pitch.parse('G4'))],
      ),
    );
    for (var voice = 2; voice <= 4; voice++) {
      measure.add(
        Rest(
          position: Fraction.zero,
          rhythm: const RhythmicDuration(NoteType.quarter),
          voice: voice,
        ),
      );
    }
    part.measures.add(measure);

    final built = LayoutEngine(
      font: font,
    ).layout(Score(parts: [part]), width: 60);
    final staff = built.systems.single.staves.single;
    final rests = staff.elements
        .where((element) => element.role == ElementRole.rest)
        .toList();
    expect(rests, hasLength(3));

    for (var i = 0; i < rests.length; i++) {
      for (var j = i + 1; j < rests.length; j++) {
        expect(
          rests[i].bounds.overlaps(rests[j].bounds),
          isFalse,
          reason: 'two rests were written in the same place',
        );
      }
      for (final element in staff.elements) {
        if (element.role != ElementRole.notehead &&
            element.role != ElementRole.stem) {
          continue;
        }
        expect(
          rests[i].bounds.deflate(0.05).overlaps(element.bounds),
          isFalse,
          reason: 'a rest was written across a ${element.role.name}',
        );
      }
    }
  });

  test('two voices on a staff keep their marks outside the pair', () {
    // The lower voice's staccato written above its notes lands among the upper
    // voice's, and reads as belonging to them.
    final part = Part(id: 'P1', name: 'Piano');
    final measure = Measure(number: '1');
    measure.attributes
      ..time = TimeSignature.simple(4, 4)
      ..clefs[1] = Clef.treble;
    final upper = Chord(
      position: Fraction.zero,
      rhythm: const RhythmicDuration(NoteType.quarter),
      stem: StemDirection.up,
      notes: [Note(pitch: Pitch.parse('G5'))],
    );
    final lower = Chord(
      position: Fraction.zero,
      rhythm: const RhythmicDuration(NoteType.quarter),
      voice: 2,
      stem: StemDirection.down,
      notes: [Note(pitch: Pitch.parse('B4'))],
      articulations: const [Articulation.staccato],
    );
    measure
      ..add(upper)
      ..add(lower);
    part.measures.add(measure);

    final built = LayoutEngine(
      font: font,
    ).layout(Score(parts: [part]), width: 60);
    final staff = built.systems.single.staves.single;
    final dot = staff.elements.firstWhere(
      (element) => element.role == ElementRole.articulation,
    );
    final stem = staff.elements.firstWhere(
      (element) =>
          element.role == ElementRole.stem && identical(element.owner, lower),
    );
    expect(
      dot.bounds.top,
      greaterThan(stem.bounds.bottom),
      reason: 'the mark was written inside the pair of voices',
    );
  });

  test('a mark on a beamed note is set clear of the beam', () {
    // The marks that hang off a note used to be placed while the chord was
    // drawn, before the beams existed: a beamed note's stem is only as long as
    // its beam turns out to need, and a mark set against the provisional
    // length was left inside the beam.
    final part = Part(id: 'P1', name: 'Piano');
    final measure = Measure(number: '1');
    measure.attributes
      ..time = TimeSignature.simple(2, 4)
      ..clefs[1] = Clef.treble;
    // An upper voice to make the staff a shared one, which is what puts the
    // lower voice's marks out past its stems.
    measure.add(
      Chord(
        position: Fraction.zero,
        rhythm: const RhythmicDuration(NoteType.half),
        stem: StemDirection.up,
        notes: [Note(pitch: Pitch.parse('G5'))],
      ),
    );
    final lower = <Chord>[];
    for (var i = 0; i < 4; i++) {
      final chord = Chord(
        position: Fraction(i, 16),
        rhythm: const RhythmicDuration(NoteType.sixteenth),
        voice: 2,
        stem: StemDirection.down,
        notes: [
          Note(pitch: Pitch.parse(const ['B4', 'G5', 'B4', 'G5'][i])),
        ],
        articulations: const [Articulation.staccato],
        beams: [
          for (var level = 1; level <= 2; level++)
            Beam(
              level: level,
              state: switch (i) {
                0 => BeamState.begin,
                3 => BeamState.end,
                _ => BeamState.continueBeam,
              },
            ),
        ],
      );
      lower.add(chord);
      measure.add(chord);
    }
    part.measures.add(measure);

    final built = LayoutEngine(
      font: font,
    ).layout(Score(parts: [part]), width: 60);
    final staff = built.systems.single.staves.single;
    final beams = staff.elements.whereType<BeamElement>().toList();
    expect(beams, isNotEmpty);

    for (final mark in staff.elements) {
      if (mark.role != ElementRole.articulation) continue;
      for (final beam in beams) {
        // Against the beam's own slope: the box around a sloping one covers
        // ground its ink never reaches.
        final span = beam.right.dx - beam.left.dx;
        final x = mark.bounds.center.dx;
        if (x < beam.left.dx || x > beam.right.dx) continue;
        final centre =
            beam.left.dy +
            (beam.right.dy - beam.left.dy) * (x - beam.left.dx) / span;
        expect(
          mark.bounds.top,
          greaterThan(centre + beam.thickness / 2 - 0.01),
          reason: 'a staccato was written inside the beam',
        );
      }
    }
  });

  test("two voices a second apart step out of each other's way", () {
    // Written at the same x they are one notehead with two stems, and neither
    // voice can be read. The down-stem voice steps to the left, since the
    // up-stem voice's noteheads belong against its stems on the right.
    final part = Part(id: 'P1', name: 'Piano');
    final measure = Measure(number: '1');
    measure.attributes
      ..time = TimeSignature.simple(4, 4)
      ..clefs[1] = Clef.treble;
    final upper = Chord(
      position: Fraction.zero,
      rhythm: const RhythmicDuration(NoteType.quarter),
      stem: StemDirection.up,
      notes: [Note(pitch: Pitch.parse('C5'))],
    );
    final lower = Chord(
      position: Fraction.zero,
      rhythm: const RhythmicDuration(NoteType.quarter),
      voice: 2,
      stem: StemDirection.down,
      notes: [Note(pitch: Pitch.parse('B4'))],
    );
    measure
      ..add(upper)
      ..add(lower);
    part.measures.add(measure);

    final built = LayoutEngine(
      font: font,
    ).layout(Score(parts: [part]), width: 60);
    final staff = built.systems.single.staves.single;
    Rect headOf(Chord chord) => staff.elements
        .firstWhere(
          (element) =>
              element.role == ElementRole.notehead &&
              identical(element.owner, chord),
        )
        .bounds;

    final high = headOf(upper);
    final low = headOf(lower);
    expect(low.overlaps(high), isFalse);
    expect(low.right, lessThanOrEqualTo(high.left + 0.01));

    // And the room it steps into was reserved: it stays inside its measure.
    expect(low.left, greaterThan(built.systems.single.measures.single.left));
  });

  group('the same note in two voices', () {
    /// A measure holding [upper] and [lower] on the first beat and a quarter
    /// rest's worth of nothing else, engraved.
    ScoreLayout layoutOf(Chord upper, Chord lower) {
      final part = Part(id: 'P1', name: 'Guitar');
      final measure = Measure(number: '1');
      measure.attributes
        ..time = TimeSignature.simple(4, 4)
        ..clefs[1] = Clef.treble;
      measure
        ..add(upper)
        ..add(lower);
      part.measures.add(measure);
      return LayoutEngine(font: font).layout(Score(parts: [part]), width: 60);
    }

    Chord voiceOf(
      int voice,
      NoteType type, {
      int dots = 0,
      String pitch = 'A4',
    }) => Chord(
      position: Fraction.zero,
      rhythm: RhythmicDuration(type, dots: dots),
      voice: voice,
      stem: voice == 1 ? StemDirection.up : StemDirection.down,
      notes: [Note(pitch: Pitch.parse(pitch))],
    );

    Rect headOf(ScoreLayout built, Chord chord) => built
        .systems
        .single
        .staves
        .single
        .elements
        .firstWhere(
          (element) =>
              element.role == ElementRole.notehead &&
              identical(element.owner, chord),
        )
        .bounds;

    test('is one notehead with a stem each way', () {
      // A melody note that is also the top of the accompaniment. Written as
      // two heads side by side it reads as a second that is not in the music.
      final upper = voiceOf(1, NoteType.quarter);
      final lower = voiceOf(2, NoteType.quarter);
      final built = layoutOf(upper, lower);
      final head = headOf(built, upper);
      expect(headOf(built, lower), head);

      final stems = built.systems.single.staves.single.elements
          .whereType<LineElement>()
          .where((element) => element.role == ElementRole.stem)
          .toList();
      expect(stems, hasLength(2));
      final up = stems.firstWhere((stem) => identical(stem.owner, upper));
      final down = stems.firstWhere((stem) => identical(stem.owner, lower));
      double farEndOf(LineElement stem) =>
          (stem.from.dy - head.center.dy).abs() >
              (stem.to.dy - head.center.dy).abs()
          ? stem.from.dy
          : stem.to.dy;
      expect(farEndOf(up), lessThan(head.top));
      expect(farEndOf(down), greaterThan(head.bottom));
      // One from each side of the head.
      expect(up.from.dx, greaterThan(head.center.dx));
      expect(down.from.dx, lessThan(head.center.dx));
    });

    test('takes the room of one note, not of two', () {
      final shared = layoutOf(
        voiceOf(1, NoteType.quarter),
        voiceOf(2, NoteType.quarter),
      );
      final apart = layoutOf(
        voiceOf(1, NoteType.quarter),
        voiceOf(2, NoteType.quarter, pitch: 'G4'),
      );
      // Neither fills its page, so each system is as wide as its music.
      expect(
        shared.systems.single.width,
        lessThan(apart.systems.single.width),
      );
    });

    test('an eighth and a quarter share it too', () {
      // The heads are the same; only the flags differ, and each voice has
      // its own stem to carry them.
      final upper = voiceOf(1, NoteType.eighth);
      final lower = voiceOf(2, NoteType.quarter);
      final built = layoutOf(upper, lower);
      expect(headOf(built, lower), headOf(built, upper));
    });

    for (final (name, upperType, upperDots, lowerType, lowerDots) in const [
      ('a half note and a quarter', NoteType.half, 0, NoteType.quarter, 0),
      (
        'a dotted note and a plain one',
        NoteType.quarter,
        1,
        NoteType.quarter,
        0,
      ),
      ('a whole note and a half', NoteType.whole, 0, NoteType.half, 0),
    ]) {
      test('$name are still written as two', () {
        // One head cannot be both: the open one says the note is held, the
        // dot that it is half as long again.
        final upper = voiceOf(1, upperType, dots: upperDots);
        final lower = voiceOf(2, lowerType, dots: lowerDots);
        final built = layoutOf(upper, lower);
        expect(
          headOf(built, lower).overlaps(headOf(built, upper)),
          isFalse,
        );
      });
    }

    test('two whole notes are written as two as well', () {
      // It is the stem each way that says one head is two voices, and a
      // whole note has none: printed once, the second voice has no note
      // there to be seen.
      final upper = voiceOf(1, NoteType.whole);
      final lower = voiceOf(2, NoteType.whole);
      final built = layoutOf(upper, lower);
      expect(headOf(built, lower).overlaps(headOf(built, upper)), isFalse);
      expect(headOf(built, lower).top, headOf(built, upper).top);
    });

    test('the showcase has a note of both voices of the guitar', () {
      final heads = <String, int>{};
      for (final staff in showcaseStaves()) {
        for (final element in staff.elements) {
          if (element.role != ElementRole.notehead) continue;
          final box = element.bounds;
          final key =
              '${staff.part.id} ${staff.pageTop.toStringAsFixed(3)} '
              '${box.left.toStringAsFixed(3)} ${box.top.toStringAsFixed(3)}';
          heads[key] = (heads[key] ?? 0) + 1;
        }
      }
      expect(heads.values.where((count) => count == 2), hasLength(1));
    });
  });
}
