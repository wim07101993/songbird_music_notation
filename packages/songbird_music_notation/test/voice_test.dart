import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songbird_music_notation/songbird_music_notation.dart';
import 'package:songbird_score/songbird_score.dart';

import 'support/showcase.dart';
import 'support/snippet.dart';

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

  test('a voice that steps aside takes its accidental with it, '
      'into room of its own', () {
    // Two voices of sixteenths. On the second of them the lower voice is a
    // second under the upper one and stands a notehead to the left of it,
    // with its flat before that again. Room was kept for the flat of a note
    // that had not moved, and it was written over the flag of the note
    // before.
    String sixteenth(String pitch, int voice, {String accidental = ''}) =>
        noteXml(
          pitch,
          type: '16th',
          duration: 1,
          voice: voice,
          stem: voice == 1 ? 'up' : 'down',
          accidental: accidental,
        );
    const backup = '<backup><duration>1</duration></backup>';
    final staff = LayoutEngine(font: font)
        .layout(
          scoreOfMeasures('''
<measure number="1">${attributesXml()}
  ${sixteenth('C5', 1)}$backup${sixteenth('G4', 2)}
  ${sixteenth('C5', 1)}$backup
  ${sixteenth('Bb4', 2, accidental: '<accidental>flat</accidental>')}
</measure>'''),
          width: 60,
        )
        .systems
        .single
        .staves
        .single;
    final flat = staff.elements.singleWhere(
      (element) => element.role == ElementRole.accidental,
    );
    final flagsBefore = staff.elements.where(
      (element) =>
          element.role == ElementRole.flag &&
          element.bounds.left < flat.bounds.left,
    );
    expect(flagsBefore, hasLength(2));
    for (final flag in flagsBefore) {
      expect(flat.bounds.left, greaterThan(flag.bounds.right));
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

  group('a voice that is alone to be seen on its staff', () {
    List<StaffLayout> stavesOf(String measures) => LayoutEngine(
      font: font,
    ).layout(scoreOfMeasures(measures), width: 120).systems.single.staves;

    // Two tied half notes, and beside them the whole note of a second voice
    // that a file keeps for playback and does not print.
    const hiddenWholeNote = '''
<backup><duration>16</duration></backup>
<note print-object="no"><pitch><step>C</step><octave>4</octave></pitch>
  <duration>16</duration><voice>2</voice><type>whole</type></note>''';
    String tiedHalves({required bool hiddenVoice}) =>
        '''
<measure number="1">${attributesXml()}
${noteXml('E4', type: 'half', duration: 8, ties: '<tie type="start"/>', notations: '<tied type="start"/>')}
${noteXml('E4', type: 'half', duration: 8, ties: '<tie type="stop"/>', notations: '<tied type="stop"/>')}
${hiddenVoice ? hiddenWholeNote : ''}
</measure>''';

    test('has its tie bowed away from its stems, '
        'whatever is hidden beside it', () {
      CurveElement tieOf(String measures) =>
          stavesOf(measures).single.elements.whereType<CurveElement>().single;
      final alone = tieOf(tiedHalves(hiddenVoice: false));
      final beside = tieOf(tiedHalves(hiddenVoice: true));

      // E4 is under the middle line: its stem goes up and its tie under it.
      expect(alone.control1.dy, greaterThan(alone.start.dy));
      expect(beside.start.dy, closeTo(alone.start.dy, 0.01));
      expect(beside.control1.dy, closeTo(alone.control1.dy, 0.01));
    });

    test('keeps its marks by its noteheads '
        'when a direction is written in another voice', () {
      // The left hand of a piano part is its fifth voice, and the dynamic
      // under it names a staff and no voice, which is read as the first.
      const dynamicUnderLeftHand = '''
<direction placement="below"><direction-type><dynamics><p/></dynamics>
  </direction-type><staff>2</staff></direction>''';
      const staccatoInLeftHand = '''
<note><pitch><step>E</step><octave>3</octave></pitch>
  <duration>4</duration><voice>5</voice><type>quarter</type>
  <stem>down</stem><staff>2</staff>
  <notations><articulations><staccato/></articulations></notations></note>''';
      String piano({required bool dynamic}) =>
          '''
<measure number="1">
<attributes><divisions>4</divisions><key><fifths>0</fifths></key>
<time><beats>4</beats><beat-type>4</beat-type></time><staves>2</staves>
<clef number="1"><sign>G</sign><line>2</line></clef>
<clef number="2"><sign>F</sign><line>4</line></clef></attributes>
<note><pitch><step>E</step><octave>5</octave></pitch><duration>16</duration>
  <voice>1</voice><type>whole</type><staff>1</staff></note>
<backup><duration>16</duration></backup>
${dynamic ? dynamicUnderLeftHand : ''}
${staccatoInLeftHand * 4}
</measure>''';

      List<double> dotsOf(String measures) => [
        for (final element in stavesOf(measures)[1].elements)
          if (element.role == ElementRole.articulation)
            element.bounds.center.dy,
      ];
      final plain = dotsOf(piano(dynamic: false));
      final marked = dotsOf(piano(dynamic: true));
      expect(plain, hasLength(4));
      expect(marked, hasLength(4));
      for (var i = 0; i < 4; i++) {
        expect(
          marked[i],
          closeTo(plain[i], 0.01),
          reason: 'the staccato moved to the far end of the stem',
        );
      }
    });
  });

  test('a rest of the line between a melody and a bass stays between them, '
      'whichever of the two the file entered first', () {
    // A file numbers its voices in the order it enters them, and the bass is
    // as often entered before the line above it as after.
    Rect restOf({required int inner, required int bass}) {
      Chord note(int beat, String pitch, int voice, NoteType type) => Chord(
        position: Fraction(beat, 4),
        rhythm: RhythmicDuration(type),
        voice: voice,
        stem: voice == 1 ? StemDirection.up : StemDirection.down,
        notes: [Note(pitch: Pitch.parse(pitch))],
      );
      final measure = Measure(number: '1');
      measure.attributes
        ..time = TimeSignature.simple(4, 4)
        ..clefs[1] = Clef.treble;
      measure
        ..add(note(0, 'G5', 1, NoteType.half))
        ..add(note(2, 'G5', 1, NoteType.half))
        ..add(note(0, 'C4', bass, NoteType.half))
        ..add(note(2, 'C4', bass, NoteType.half))
        ..add(
          Rest(
            position: Fraction.zero,
            rhythm: const RhythmicDuration(NoteType.quarter),
            voice: inner,
          ),
        )
        ..add(note(1, 'B4', inner, NoteType.quarter))
        ..add(note(2, 'B4', inner, NoteType.half));
      final part = Part(id: 'P1', name: 'Ensemble')..measures.add(measure);
      final staff = LayoutEngine(
        font: font,
      ).layout(Score(parts: [part]), width: 80).systems.single.staves.single;
      return staff.elements
          .firstWhere((element) => element.role == ElementRole.rest)
          .bounds;
    }

    final enteredLast = restOf(inner: 3, bass: 2);
    final enteredSecond = restOf(inner: 2, bass: 3);
    // The staff runs from 0 at its top line to 4 at its bottom one, and the
    // rest was pushed out under the stems of the bass, past 9.
    expect(enteredLast.top, greaterThan(-0.5));
    expect(enteredLast.bottom, lessThan(4.5));
    expect(enteredLast.top, closeTo(enteredSecond.top, 0.01));
  });

  test('the rests of three voices that rest together '
      'are written one over the other', () {
    // The rest of the voice in the middle was drawn last, into the little
    // that the two around it had left, and lay on both of them. Which of
    // the three that is, is not said by its number: a file may write the
    // bass before it.
    for (final (middle, bass) in const [(2, 3), (3, 2)]) {
      final measure = Measure(number: '1');
      measure.attributes
        ..time = TimeSignature.simple(1, 4)
        ..clefs[1] = Clef.treble;
      for (final (voice, pitch, stem) in [
        (1, 'B4', StemDirection.up),
        (middle, 'G4', StemDirection.up),
        (bass, 'D4', StemDirection.down),
      ]) {
        measure
          ..add(
            Rest(
              position: Fraction.zero,
              rhythm: const RhythmicDuration(NoteType.eighth),
              voice: voice,
            ),
          )
          ..add(
            Chord(
              position: Fraction(1, 8),
              rhythm: const RhythmicDuration(NoteType.eighth),
              voice: voice,
              stem: stem,
              notes: [Note(pitch: Pitch.parse(pitch))],
            ),
          );
      }
      final staff = LayoutEngine(font: font)
          .layout(
            Score(
              parts: [Part(id: 'P1', name: 'Ensemble')..measures.add(measure)],
            ),
            width: 60,
          )
          .systems
          .single
          .staves
          .single;
      final rests = [
        for (final element in staff.elements)
          if (element.role == ElementRole.rest) element,
      ]..sort((a, b) => a.bounds.top.compareTo(b.bounds.top));
      expect(rests.map((rest) => (rest.owner! as Rest).voice), [
        1,
        middle,
        bass,
      ]);
      for (var i = 1; i < rests.length; i++) {
        expect(
          rests[i].bounds.top,
          greaterThanOrEqualTo(rests[i - 1].bounds.bottom),
          reason: 'with the middle voice numbered $middle',
        );
      }
    }
  });

  test('a rest of the lower voice is written under the upper one '
      'when the score leaves the stems to the layout', () {
    // Which voice is the upper one was read off the stems, also off those
    // the layout had turned itself: by the pitch of each note, which sends
    // the stems of a high voice down. The rest of the lower voice went over
    // the notes of the upper one.
    Rect restBy({required bool upperVoiceRests}) {
      final measure = Measure(number: '1');
      measure.attributes
        ..time = TimeSignature.simple(2, 4)
        ..clefs[1] = Clef.treble;
      final resting = upperVoiceRests ? 1 : 2;
      for (final (voice, pitches) in const [
        (1, ['C5', 'E5']),
        (2, ['E4', 'G4']),
      ]) {
        for (final (i, pitch) in pitches.indexed) {
          measure.add(
            i == 0 && voice == resting
                ? Rest(
                    position: Fraction.zero,
                    rhythm: const RhythmicDuration(NoteType.quarter),
                    voice: voice,
                  )
                : Chord(
                    position: Fraction(i, 4),
                    rhythm: const RhythmicDuration(NoteType.quarter),
                    voice: voice,
                    notes: [Note(pitch: Pitch.parse(pitch))],
                  ),
          );
        }
      }
      final staff = LayoutEngine(font: font)
          .layout(
            Score(
              parts: [Part(id: 'P1', name: 'Duo')..measures.add(measure)],
            ),
            width: 60,
          )
          .systems
          .single
          .staves
          .single;
      final rest = staff.elements.singleWhere(
        (element) => element.role == ElementRole.rest,
      );
      final other = staff.elements.firstWhere(
        (element) =>
            element.role == ElementRole.notehead &&
            (element.owner! as Chord).position == Fraction.zero,
      );
      return rest.bounds.translate(0, -other.bounds.center.dy);
    }

    // Each seen from the note of the other voice that sounds with it.
    expect(restBy(upperVoiceRests: false).top, greaterThan(0));
    expect(restBy(upperVoiceRests: true).bottom, lessThan(0));
  });

  test('a rest is engraved by a beam between two notes '
      'that are written at one moment', () {
    // Two lines a file numbers as one voice, the beam of the upper beginning
    // as that of the lower ends: one beam level then joins a note to one that
    // stands left of it. The stretch of such a beam over a rest was asked
    // for with its ends the wrong way about, and the layout failed.
    final measure = Measure(number: '1');
    measure.attributes
      ..time = TimeSignature.simple(3, 8)
      ..clefs[1] = Clef.treble;
    Chord eighth(String pitch, int at, StemDirection stem, BeamState state) =>
        Chord(
          position: Fraction(at, 8),
          rhythm: const RhythmicDuration(NoteType.eighth),
          stem: stem,
          notes: [Note(pitch: Pitch.parse(pitch))],
          beams: [Beam(level: 1, state: state)],
        );
    measure
      ..add(eighth('C5', 1, StemDirection.up, BeamState.begin))
      ..add(eighth('D5', 2, StemDirection.up, BeamState.end))
      ..add(eighth('E4', 0, StemDirection.down, BeamState.begin))
      ..add(eighth('F4', 1, StemDirection.down, BeamState.end))
      ..add(
        Rest(
          position: Fraction.zero,
          rhythm: const RhythmicDuration(NoteType.quarter),
          voice: 2,
        ),
      );
    final score = Score(
      parts: [Part(id: 'P1', name: 'Duo')..measures.add(measure)],
    );
    final staff = LayoutEngine(
      font: font,
    ).layout(score, width: 60).systems.single.staves.single;
    expect(
      staff.elements.where((element) => element.role == ElementRole.rest),
      hasLength(1),
    );
  });

  test('the dot of a voice that steps aside is past every note '
      'of the voice it steps aside for', () {
    // The upper voice has a second, whose upper note is across the stem to
    // the right. The lower voice, a second under it, steps out of its way
    // and puts its dot past the notes of the upper voice: past the first of
    // them only, so that the dot was on the head across the stem.
    final staff = LayoutEngine(font: font)
        .layout(
          scoreOfMeasures('''
<measure number="1">${attributesXml()}
  ${noteXml('A4', type: 'half', duration: 12, dots: 1, stem: 'up')}
  ${noteXml('B4', type: 'half', duration: 12, dots: 1, chord: true)}
  ${noteXml('A4', stem: 'up')}
  <backup><duration>16</duration></backup>
  ${noteXml('G4', type: 'half', duration: 12, dots: 1, voice: 2, stem: 'down')}
  ${noteXml('F4', voice: 2, stem: 'down')}
</measure>
'''),
          width: 60,
        )
        .systems
        .single
        .staves
        .single;
    List<GlyphElement> glyphsOf(ElementRole role) => [
      for (final element in staff.elements.whereType<GlyphElement>())
        if (element.role == role) element,
    ];
    final heads = glyphsOf(ElementRole.notehead);
    final dots = glyphsOf(ElementRole.augmentationDot);
    expect(heads, hasLength(5));
    expect(dots, hasLength(3));
    for (final dot in dots) {
      for (final head in heads) {
        expect(
          dot.bounds.overlaps(head.bounds),
          isFalse,
          reason:
              'the dot of ${(dot.owner! as Chord).notes.first.pitch} '
              'at ${dot.bounds} and a head at ${head.bounds}',
        );
      }
    }
  });

  group('a voice that moves between the staves of an instrument', () {
    /// Four sixteenths and a quarter on a piano, the sixteenths in the voice
    /// and on the staff that [voices] and [staves] name for each, the stems
    /// of the left hand up and those of the right hand down.
    Part pianoWith({required List<int> staves, required List<int> voices}) {
      final measure = Measure(number: '1');
      measure.attributes
        ..time = TimeSignature.simple(2, 4)
        ..staves = 2
        ..clefs[1] = Clef.treble
        ..clefs[2] = Clef.bass;
      const pitches = {
        1: ['E4', 'G4', 'C5', 'E5'],
        2: ['C3', 'G3', 'C3', 'G3'],
      };
      for (var i = 0; i < 4; i++) {
        final state = switch (i) {
          0 => BeamState.begin,
          3 => BeamState.end,
          _ => BeamState.continueBeam,
        };
        measure.add(
          Chord(
            position: Fraction(i, 16),
            rhythm: const RhythmicDuration(NoteType.sixteenth),
            staff: staves[i],
            voice: voices[i],
            stem: staves[i] == 1 ? StemDirection.down : StemDirection.up,
            notes: [Note(pitch: Pitch.parse(pitches[staves[i]]![i]))],
            beams: [
              Beam(level: 1, state: state),
              Beam(level: 2, state: state),
            ],
          ),
        );
      }
      measure.add(
        Chord(
          position: Fraction(1, 4),
          rhythm: const RhythmicDuration(NoteType.quarter),
          staff: 2,
          voice: voices.first,
          notes: [Note(pitch: Pitch.parse('C3'))],
        ),
      );
      return Part(id: 'P1', name: 'Piano')..measures.add(measure);
    }

    SystemLayout engrave(Part piano) => LayoutEngine(
      font: font,
    ).layout(Score(parts: [piano]), width: 60).systems.single;

    double roomBetweenStaves(SystemLayout system) =>
        system.staves.last.pageTop - system.staves.first.pageBottom;

    test('has its notes joined by one beam between the staves', () {
      // Left to the staves, the two notes of each hand were a beginning
      // without an end and an end without a beginning, and all four were
      // printed with flags.
      final piano = pianoWith(staves: [2, 2, 1, 1], voices: [5, 5, 5, 5]);
      final system = engrave(piano);
      for (final staff in system.staves) {
        expect(
          staff.elements.where(
            (element) =>
                element.role == ElementRole.flag ||
                element.role == ElementRole.beam,
          ),
          isEmpty,
          reason: 'staff ${staff.staffNumber} drew its notes on their own',
        );
      }

      // Two beams, as sixteenths have, from the first stem to the last.
      final beams = system.elements.whereType<BeamElement>().toList();
      final stems =
          system.elements
              .whereType<LineElement>()
              .where((element) => element.role == ElementRole.stem)
              .toList()
            ..sort((a, b) => a.from.dx.compareTo(b.from.dx));
      expect(beams, hasLength(2));
      expect(stems, hasLength(4));
      for (final beam in beams) {
        expect(beam.left.dx, closeTo(stems.first.from.dx, 0.01));
        expect(beam.right.dx, closeTo(stems.last.from.dx, 0.01));
      }

      // Between the hands: under the notes of the right and over those of
      // the left, with every stem running from its note to the beams.
      Rect headOf(Object? chord) {
        for (final staff in system.staves) {
          for (final element in staff.elements) {
            if (element.role == ElementRole.notehead &&
                identical(element.owner, chord)) {
              return element.bounds.translate(0, staff.pageTop - system.top);
            }
          }
        }
        throw StateError('no notehead is drawn for $chord');
      }

      final stack = beams
          .map((beam) => beam.bounds)
          .reduce((a, b) => a.expandToInclude(b));
      for (final (index, stem) in stems.indexed) {
        final head = headOf(stem.owner);
        final ends = [stem.from.dy, stem.to.dy]..sort();
        if (index < 2) {
          // The left hand, under the beams: up from the note to their top.
          expect(head.top, greaterThan(stack.bottom));
          expect(ends.first, closeTo(stack.top, 0.01));
          expect(ends.last, closeTo(head.center.dy, 0.6));
        } else {
          // The right hand, over them: down from the note to their foot.
          expect(head.bottom, lessThan(stack.top));
          expect(ends.first, closeTo(head.center.dy, 0.6));
          expect(ends.last, closeTo(stack.bottom, 0.01));
        }
      }
    });

    /// Every beam and stem the system drew between the staves, as boxes in
    /// the y of the system. A beam is flat here, so its box is its ink.
    List<Rect> inkBetweenStaves(SystemLayout system) => [
      for (final element in system.elements)
        if (element.role == ElementRole.beam ||
            element.role == ElementRole.stem)
          element.bounds,
    ];

    test('is slurred clear of that beam', () {
      // The slur was drawn from the one note to the other without a look at
      // what stands between: out of the stem of the first, and through the
      // beam.
      final piano = pianoWith(staves: [2, 2, 1, 1], voices: [5, 5, 5, 5]);
      final sixteenths = piano.measures.single.events.whereType<Chord>();
      piano.spanners.add(
        Slur(start: sixteenths.first, end: sixteenths.elementAt(3)),
      );
      final system = engrave(piano);
      final ink = inkBetweenStaves(system);
      expect(ink, hasLength(6));

      final curves = [
        for (final element in system.elements)
          if (element case CurveElement(role: ElementRole.slur))
            (curve: element, below: 0.0),
        for (final staff in system.staves)
          for (final element in staff.elements)
            if (element case CurveElement(role: ElementRole.slur))
              (curve: element, below: staff.pageTop - system.top),
      ];
      expect(curves, hasLength(1));
      final (:curve, :below) = curves.single;
      for (var i = 0; i <= 40; i++) {
        final point = curve.pointAt(i / 40).translate(0, below);
        for (final box in ink) {
          expect(
            box.inflate(0.1).contains(point),
            isFalse,
            reason: 'the slur runs through $box at $point',
          );
        }
      }
    });

    /// The same four sixteenths, with a slur the file wants over the two
    /// notes of the left hand: on the side of their stems, which go up to
    /// the beam between the staves.
    Part pianoSlurredOverTheLeftHand() {
      final piano = pianoWith(staves: [2, 2, 1, 1], voices: [5, 5, 5, 5]);
      final sixteenths = piano.measures.single.events.whereType<Chord>();
      piano.spanners.add(
        Slur(
          start: sixteenths.first,
          end: sixteenths.elementAt(1),
          placement: Placement.above,
        ),
      );
      return piano;
    }

    test('has a slur of one hand written past the stems that go to that '
        'beam', () {
      // A staff draws its slurs before the system has drawn those stems,
      // and took the notes for notes without any: the slur lay on the
      // noteheads, through the stems.
      final system = engrave(pianoSlurredOverTheLeftHand());
      final ink = inkBetweenStaves(system);
      expect(ink, hasLength(6));

      final lower = system.staves.last;
      final curve = lower.elements.whereType<CurveElement>().singleWhere(
        (element) => element.role == ElementRole.slur,
      );
      for (var i = 0; i <= 40; i++) {
        final point = curve
            .pointAt(i / 40)
            .translate(0, lower.pageTop - system.top);
        for (final box in ink) {
          expect(
            box.inflate(0.1).contains(point),
            isFalse,
            reason: 'the slur runs through $box at $point',
          );
        }
      }
    });

    test('still has its stems run from note to beam '
        'when room is made between the staves for what is written there', () {
      // The slur over the beam is in the room between the staves, which is
      // made larger for it, and the beam is worked out for where the staves
      // end up.
      final plain = engrave(
        pianoWith(staves: [2, 2, 1, 1], voices: [5, 5, 5, 5]),
      );
      final system = engrave(pianoSlurredOverTheLeftHand());
      expect(
        roomBetweenStaves(system),
        greaterThan(roomBetweenStaves(plain) + 0.5),
      );

      final stack = system.elements
          .whereType<BeamElement>()
          .map((beam) => beam.bounds)
          .reduce((a, b) => a.expandToInclude(b));
      final stems = system.elements.whereType<LineElement>().where(
        (element) => element.role == ElementRole.stem,
      );
      expect(stems, hasLength(4));
      for (final stem in stems) {
        final staff = system.staves.firstWhere(
          (staff) => staff.elements.any(
            (element) =>
                element.role == ElementRole.notehead &&
                identical(element.owner, stem.owner),
          ),
        );
        final head = staff.elements
            .firstWhere(
              (element) =>
                  element.role == ElementRole.notehead &&
                  identical(element.owner, stem.owner),
            )
            .bounds
            .translate(0, staff.pageTop - system.top);
        final ends = [stem.from.dy, stem.to.dy]..sort();
        final isOfTheLeftHand = staff.staffNumber == 2;
        if (isOfTheLeftHand) {
          expect(ends.first, closeTo(stack.top, 0.01));
          expect(ends.last, closeTo(head.center.dy, 0.6));
        } else {
          expect(ends.first, closeTo(head.center.dy, 0.6));
          expect(ends.last, closeTo(stack.bottom, 0.01));
        }
      }
    });

    test('is not read into a file that counts the voices of each hand '
        'from one', () {
      // "Voice 1" is then two lines that sound together, one on each staff,
      // and the beam of each stays on its own.
      final measure = pianoWith(
        staves: [1, 1, 1, 1],
        voices: [1, 1, 1, 1],
      ).measures.single;
      final leftHand = pianoWith(
        staves: [2, 2, 2, 2],
        voices: [1, 1, 1, 1],
      ).measures.single;
      for (final event in leftHand.events) {
        if (event is Chord && event.isBeamed) measure.add(event);
      }
      final system = engrave(
        Part(id: 'P1', name: 'Piano')..measures.add(measure),
      );
      expect(system.elements.whereType<BeamElement>(), isEmpty);
      for (final staff in system.staves) {
        expect(
          staff.elements.whereType<BeamElement>(),
          hasLength(2),
          reason: 'staff ${staff.staffNumber}',
        );
        expect(
          staff.elements.where((element) => element.role == ElementRole.flag),
          isEmpty,
        );
      }
    });

    test('keeps a mark of the left hand by the notes of the left hand', () {
      // Each staff took every stem that goes to the beam for ink of its own,
      // those of the other hand too. A trill of the left hand under a note of
      // the right was written over that note, and the staves were set twice
      // as far apart to hold it.
      final plain = engrave(
        pianoWith(staves: [2, 2, 1, 1], voices: [5, 5, 5, 5]),
      );
      final piano = pianoWith(staves: [2, 2, 1, 1], voices: [5, 5, 5, 5]);
      piano.measures.single.add(
        Chord(
          position: Fraction(2, 16),
          rhythm: const RhythmicDuration(NoteType.eighth),
          staff: 2,
          voice: 6,
          stem: StemDirection.down,
          notes: [Note(pitch: Pitch.parse('E2'))],
          ornaments: const [Ornament.trillMark],
        ),
      );
      final system = engrave(piano);
      final upper = system.staves.first;
      final lower = system.staves.last;
      final trill = lower.elements.singleWhere(
        (element) => element.role == ElementRole.ornament,
      );
      expect(
        lower.pageTop + trill.bounds.top,
        greaterThan(upper.pageBottom),
        reason: 'the trill is written among the notes of the right hand',
      );
      expect(roomBetweenStaves(system), lessThan(roomBetweenStaves(plain) + 4));
    });

    test('has the words of the right hand printed between the staves', () {
      // The words go under all that the staff draws, and the stems of the
      // left hand, which end at the beam, were counted as drawn by the right:
      // the words landed on the lines of the lower staff.
      final plain = engrave(
        pianoWith(staves: [2, 2, 1, 1], voices: [5, 5, 5, 5]),
      );
      final piano = pianoWith(staves: [2, 2, 1, 1], voices: [5, 5, 5, 5]);
      piano.measures.single.events.whereType<Chord>().elementAt(2).lyrics = [
        Lyric(text: 'la'),
      ];
      final system = engrave(piano);
      final upper = system.staves.first;
      final lower = system.staves.last;
      final words = upper.elements.singleWhere(
        (element) => element.role == ElementRole.lyric,
      );
      expect(upper.pageTop + words.bounds.bottom, lessThan(lower.pageTop));
      expect(roomBetweenStaves(system), lessThan(roomBetweenStaves(plain) + 5));
    });

    test('has the words of the right hand printed between the staves '
        'when it is a slur that goes to the other staff', () {
      // The slur is drawn by the staff it begins on and ends far below it.
      // Counted as music of that staff, it sent the words under the right
      // hand down past the left.
      Part pianoWithWords() {
        final piano = pianoWith(staves: [1, 1, 1, 1], voices: [1, 1, 1, 1]);
        piano.measures.single.events.whereType<Chord>().first.lyrics = [
          Lyric(text: 'la'),
        ];
        return piano;
      }

      final plain = engrave(pianoWithWords());
      final piano = pianoWithWords();
      final chords = piano.measures.single.events.whereType<Chord>();
      piano.spanners.add(Slur(start: chords.elementAt(3), end: chords.last));
      final system = engrave(piano);
      final upper = system.staves.first;
      final lower = system.staves.last;
      expect(
        upper.elements.where((element) => element.role == ElementRole.slur),
        hasLength(1),
      );
      final words = upper.elements.singleWhere(
        (element) => element.role == ElementRole.lyric,
      );
      expect(upper.pageTop + words.bounds.bottom, lessThan(lower.pageTop));
      expect(roomBetweenStaves(system), lessThan(roomBetweenStaves(plain) + 2));
    });

    /// A piano measure of sixteenths under one beam of one voice, each with
    /// its pitch, its staff and the way the file turns its stem, and a
    /// quarter of the left hand after them.
    Part pianoBeamingTogether(
      List<({String pitch, int staff, StemDirection stem})> sixteenths,
    ) {
      final measure = Measure(number: '1');
      measure.attributes
        ..time = TimeSignature.simple(2, 4)
        ..staves = 2
        ..clefs[1] = Clef.treble
        ..clefs[2] = Clef.bass;
      for (final (i, sixteenth) in sixteenths.indexed) {
        final state = i == 0
            ? BeamState.begin
            : i == sixteenths.length - 1
            ? BeamState.end
            : BeamState.continueBeam;
        measure.add(
          Chord(
            position: Fraction(i, 16),
            rhythm: const RhythmicDuration(NoteType.sixteenth),
            staff: sixteenth.staff,
            voice: 5,
            stem: sixteenth.stem,
            notes: [Note(pitch: Pitch.parse(sixteenth.pitch))],
            beams: [
              Beam(level: 1, state: state),
              Beam(level: 2, state: state),
            ],
          ),
        );
      }
      measure.add(
        Chord(
          position: Fraction(1, 4),
          rhythm: const RhythmicDuration(NoteType.quarter),
          staff: 2,
          voice: 5,
          notes: [Note(pitch: Pitch.parse('C3'))],
        ),
      );
      return Part(id: 'P1', name: 'Piano')..measures.add(measure);
    }

    test('is given the room for a beam that lies outside the two staves', () {
      // With every stem of the group turned the same way the beam is over
      // the upper staff or under the lower one. No staff counted it, so the
      // system was not as high as what it drew, and the beam ran into the
      // system next to it.
      const up = StemDirection.up;
      const down = StemDirection.down;
      for (final sixteenths in const [
        [
          (pitch: 'C3', staff: 2, stem: up),
          (pitch: 'G3', staff: 2, stem: up),
          (pitch: 'C6', staff: 1, stem: up),
          (pitch: 'E6', staff: 1, stem: up),
        ],
        [
          (pitch: 'E4', staff: 1, stem: down),
          (pitch: 'G4', staff: 1, stem: down),
          (pitch: 'C2', staff: 2, stem: down),
          (pitch: 'E2', staff: 2, stem: down),
        ],
      ]) {
        final system = engrave(pianoBeamingTogether(sixteenths));
        final top = -system.staves.first.contentTop;
        final bottom =
            system.staves.last.pageBottom -
            system.top +
            system.staves.last.contentBottom;
        final ink = inkBetweenStaves(system);
        expect(ink, hasLength(6));
        for (final box in ink) {
          expect(box.top, greaterThanOrEqualTo(top - 0.01));
          expect(box.bottom, lessThanOrEqualTo(bottom + 0.01));
        }
      }
    });

    test('is given the room for a slur to the other staff '
        'that is bowed over the upper one', () {
      // Such a slur is in the room between the staves for most of its way,
      // and was counted nowhere. Where the file bows it over the notes of
      // the right hand it rises past the top of the system.
      const down = StemDirection.down;
      final piano = pianoBeamingTogether(const [
        (pitch: 'C6', staff: 1, stem: down),
        (pitch: 'E5', staff: 1, stem: down),
        (pitch: 'C5', staff: 1, stem: down),
        (pitch: 'E5', staff: 1, stem: down),
      ]);
      final chords = piano.measures.single.events.whereType<Chord>();
      piano.spanners.add(
        Slur(
          start: chords.first,
          end: chords.last,
          placement: Placement.above,
        ),
      );
      final system = engrave(piano);
      final upper = system.staves.first;
      final slur = upper.elements.whereType<CurveElement>().singleWhere(
        (element) => element.role == ElementRole.slur,
      );
      final highest = [
        for (var i = 0; i <= 40; i++) slur.pointAt(i / 40).dy,
      ].reduce(math.min);
      expect(highest, lessThan(-2));
      expect(upper.contentTop, greaterThanOrEqualTo(-highest));
    });

    test('keeps the stem of its one note that has one', () {
      // A beam from a note to a note the file writes without a stem is no
      // beam between the staves: there is one stem, and nothing to join it
      // to. Left to the system, that note had no stem and no flag either.
      final piano = pianoBeamingTogether(const [
        (pitch: 'C3', staff: 2, stem: StemDirection.up),
        (pitch: 'C5', staff: 1, stem: StemDirection.down),
      ]);
      piano.measures.single.events.whereType<Chord>().elementAt(1).printStem =
          false;
      final system = engrave(piano);
      expect(inkBetweenStaves(system), isEmpty);
      final lower = system.staves.last;
      final leftHand = piano.measures.single.events.first;
      expect(
        lower.elements.where(
          (element) =>
              element.role == ElementRole.stem &&
              identical(element.owner, leftHand),
        ),
        hasLength(1),
      );
      expect(
        lower.elements.where(
          (element) =>
              element.role == ElementRole.flag &&
              identical(element.owner, leftHand),
        ),
        hasLength(1),
      );
    });

    test('has each stem on the side of its note that it leaves', () {
      // A score that leaves its stems to the layout: each staff turns them by
      // where its notes are, and the system then draws them all one way, to
      // one beam. A stem turned round stood where it was meant to, on the
      // wrong side of its notehead.
      const none = StemDirection.none;
      final system = engrave(
        pianoBeamingTogether(const [
          (pitch: 'F3', staff: 2, stem: none),
          (pitch: 'A3', staff: 2, stem: none),
          (pitch: 'C4', staff: 1, stem: none),
          (pitch: 'E4', staff: 1, stem: none),
        ]),
      );
      final stems = system.elements.whereType<LineElement>().where(
        (element) => element.role == ElementRole.stem,
      );
      expect(stems, hasLength(4));
      for (final stem in stems) {
        final staff = system.staves.firstWhere(
          (staff) => staff.elements.any(
            (element) =>
                element.role == ElementRole.notehead &&
                identical(element.owner, stem.owner),
          ),
        );
        final head = staff.elements
            .firstWhere(
              (element) =>
                  element.role == ElementRole.notehead &&
                  identical(element.owner, stem.owner),
            )
            .bounds
            .translate(0, staff.pageTop - system.top);
        final goesUp = math.min(stem.from.dy, stem.to.dy) < head.top;
        expect(
          stem.from.dx,
          closeTo(goesUp ? head.right : head.left, 0.15),
          reason: 'a stem that goes ${goesUp ? 'up' : 'down'}',
        );
      }
    });

    test('is not read into two hands that take turns in one voice', () {
      // Each hand beams its notes over the rests the other plays in, so the
      // beam of the one begins before that of the other ends. Read as one
      // line, the second beginning replaced the first, and its end closed a
      // beam from the left hand to the right.
      final measure = Measure(number: '1');
      measure.attributes
        ..time = TimeSignature.simple(2, 4)
        ..staves = 2
        ..clefs[1] = Clef.treble
        ..clefs[2] = Clef.bass;
      for (var i = 0; i < 4; i++) {
        final isOfTheRightHand = i.isEven;
        final state = i < 2 ? BeamState.begin : BeamState.end;
        measure
          ..add(
            Chord(
              position: Fraction(i, 16),
              rhythm: const RhythmicDuration(NoteType.sixteenth),
              staff: isOfTheRightHand ? 1 : 2,
              stem: isOfTheRightHand ? StemDirection.up : StemDirection.down,
              notes: [Note(pitch: Pitch.parse(isOfTheRightHand ? 'G5' : 'C3'))],
              beams: [
                Beam(level: 1, state: state),
                Beam(level: 2, state: state),
              ],
            ),
          )
          ..add(
            Rest(
              position: Fraction(i, 16),
              rhythm: const RhythmicDuration(NoteType.sixteenth),
              staff: isOfTheRightHand ? 2 : 1,
            ),
          );
      }
      final system = engrave(
        Part(id: 'P1', name: 'Piano')..measures.add(measure),
      );
      expect(inkBetweenStaves(system), isEmpty);
      for (final staff in system.staves) {
        expect(
          staff.elements.whereType<BeamElement>(),
          hasLength(2),
          reason: 'staff ${staff.staffNumber}',
        );
        expect(
          staff.elements.where((element) => element.role == ElementRole.flag),
          isEmpty,
          reason: 'staff ${staff.staffNumber}',
        );
      }
    });

    /// Three quarters of a triplet on the staves [staves] name, the number
    /// of the triplet asked for [placement] them.
    Part pianoWithTriplet({
      required List<int> staves,
      required Placement placement,
    }) {
      final measure = Measure(number: '1');
      measure.attributes
        ..time = TimeSignature.simple(2, 4)
        ..staves = 2
        ..clefs[1] = Clef.treble
        ..clefs[2] = Clef.bass;
      final notes = [
        for (var i = 0; i < 3; i++)
          Chord(
            position: Fraction(i, 6),
            rhythm: const RhythmicDuration(
              NoteType.quarter,
              timeModification: TimeModification.triplet,
            ),
            staff: staves[i],
            voice: 5,
            notes: [Note(pitch: Pitch.parse(staves[i] == 1 ? 'C5' : 'E3'))],
          ),
      ];
      notes.forEach(measure.add);
      return Part(id: 'P1', name: 'Piano')
        ..measures.add(measure)
        ..spanners.add(
          Tuplet(start: notes.first, end: notes.last, placement: placement),
        );
    }

    test('has the number of a triplet that it plays with both hands', () {
      // Each staff looked for both ends of the triplet among its own notes
      // and found one: neither wrote the number, and the three notes read
      // as three plain quarters in a measure of two.
      for (final (staves, placement) in const [
        ([2, 2, 1], Placement.above),
        ([1, 1, 2], Placement.below),
      ]) {
        final system = engrave(
          pianoWithTriplet(staves: staves, placement: placement),
        );
        final numbers = [
          for (final staff in system.staves)
            for (final element in staff.elements.whereType<TextElement>())
              if (element.role == ElementRole.tuplet)
                (staff: staff, number: element),
        ];
        expect(numbers, hasLength(1), reason: '$staves');
        final (:staff, :number) = numbers.single;
        expect(number.text, '3');
        expect(staff.staffNumber, staves.first, reason: 'where it begins');

        // Past the notes of both hands, on the side it is asked for.
        final heads = [
          for (final staff in system.staves)
            for (final element in staff.elements.whereType<GlyphElement>())
              if (element.role == ElementRole.notehead)
                element.bounds.shift(Offset(0, staff.pageTop)),
        ];
        expect(heads, hasLength(3));
        final written = number.bounds.shift(Offset(0, staff.pageTop));
        for (final head in heads) {
          if (placement == Placement.above) {
            expect(written.bottom, lessThan(head.top), reason: '$staves');
          } else {
            expect(written.top, greaterThan(head.bottom), reason: '$staves');
          }
        }
        expect(
          written.center.dx,
          inInclusiveRange(
            heads.map((head) => head.left).reduce(math.min),
            heads.map((head) => head.right).reduce(math.max),
          ),
        );
        // And in room that the system has for it.
        expect(
          written.top,
          greaterThanOrEqualTo(
            system.staves.first.pageTop - system.staves.first.contentTop,
          ),
        );
        expect(written.bottom, lessThanOrEqualTo(system.top + system.height));
      }
    });

    test('has the tie of a note that it hands from one hand to the other', () {
      // Middle C held from the staff of the left hand into that of the
      // right. A tie was drawn only where both of its notes were on one
      // staff, and this one by neither.
      final measure = Measure(number: '1');
      measure.attributes
        ..time = TimeSignature.simple(4, 4)
        ..staves = 2
        ..clefs[1] = Clef.treble
        ..clefs[2] = Clef.bass;
      final held = Chord(
        position: Fraction.zero,
        rhythm: const RhythmicDuration(NoteType.half),
        staff: 2,
        voice: 5,
        notes: [Note(pitch: Pitch.parse('C4'), tie: TieState.start)],
      );
      final heldOn = Chord(
        position: Fraction(1, 2),
        rhythm: const RhythmicDuration(NoteType.half),
        voice: 5,
        notes: [Note(pitch: Pitch.parse('C4'), tie: TieState.stop)],
      );
      measure
        ..add(held)
        ..add(heldOn);
      final system = engrave(
        Part(id: 'P1', name: 'Piano')
          ..measures.add(measure)
          ..spanners.add(
            Tie(start: held, end: heldOn, startNoteIndex: 0, endNoteIndex: 0),
          ),
      );

      final ties = [
        for (final staff in system.staves)
          for (final element in staff.elements.whereType<CurveElement>())
            if (element.role == ElementRole.tie) (staff: staff, tie: element),
      ];
      expect(ties, hasLength(1));
      final (:staff, :tie) = ties.single;
      expect(staff.staffNumber, 2, reason: 'the staff it begins on');

      Rect headOn(int staffNumber) {
        final staff = system.staves[staffNumber - 1];
        return staff.elements
            .whereType<GlyphElement>()
            .singleWhere((element) => element.role == ElementRole.notehead)
            .bounds
            .shift(Offset(0, staff.pageTop));
      }

      // From the one notehead to the other, at the height each is at.
      final from = tie.start.translate(0, staff.pageTop);
      final to = tie.end.translate(0, staff.pageTop);
      expect(from.dx, closeTo(headOn(2).right, 0.5));
      expect(from.dy, closeTo(headOn(2).center.dy, 1));
      expect(to.dx, closeTo(headOn(1).left, 0.5));
      expect(to.dy, closeTo(headOn(1).center.dy, 1));
    });
  });
}
