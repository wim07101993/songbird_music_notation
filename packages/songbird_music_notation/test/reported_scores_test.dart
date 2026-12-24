import 'package:flutter_test/flutter_test.dart';
import 'package:songbird_music_notation/songbird_music_notation.dart';
import 'package:songbird_score/songbird_score.dart';

import 'support/showcase.dart';
import 'support/snippet.dart';

/// Passages of real scores that came out wrong, cut down to what was wrong
/// with them.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadShowcase);

  ScoreLayout engrave(String measures, {double width = 200, int? perSystem}) =>
      LayoutEngine(
        font: font,
        style: EngravingStyle(measuresPerSystem: perSystem),
      ).layout(scoreOfMeasures(measures), width: width);

  Iterable<LayoutElement> withRole(StaffLayout staff, ElementRole role) =>
      staff.elements.where((element) => element.role == role);

  const forward =
      '<barline location="left"><bar-style>heavy-light</bar-style>\n'
      '<repeat direction="forward"/></barline>';
  const backward =
      '<barline location="right"><bar-style>light-heavy</bar-style>\n'
      '<repeat direction="backward"/></barline>';
  final whole = noteXml('C5', type: 'whole', duration: 16);

  test('chords that change over a rest are written side by side', () {
    String harmony(String step, int offset) =>
        '<harmony><root><root-step>$step</root-step></root>'
        '<kind>minor-seventh</kind><offset>$offset</offset></harmony>';
    final built = engrave(
      '<measure number="1">${attributesXml()}$restMeasureXml'
      '${harmony('C', -16)}${harmony('F', -8)}${harmony('G', -4)}</measure>',
    );
    final lefts = <Object, double>{};
    final rights = <Object, double>{};
    for (final element in withRole(
      built.systems.single.staves.single,
      ElementRole.chordSymbol,
    )) {
      final harmony = element.source!;
      final box = element.bounds;
      if (box.left < (lefts[harmony] ?? double.infinity)) {
        lefts[harmony] = box.left;
      }
      if (box.right > (rights[harmony] ?? 0)) rights[harmony] = box.right;
    }
    final symbols = lefts.keys.toList()
      ..sort((a, b) => lefts[a]!.compareTo(lefts[b]!));
    expect(symbols, hasLength(3));
    for (var i = 1; i < symbols.length; i++) {
      expect(lefts[symbols[i]], greaterThan(rights[symbols[i - 1]]!));
    }
  });

  test('a repeat at the head of a system stands after the clef and key', () {
    final built = engrave(
      '<measure number="1">${attributesXml(fifths: 2)}$whole</measure>\n'
      '<measure number="2">$forward$whole</measure>',
      perSystem: 1,
    );
    final staff = built.systems[1].staves.single;
    final signature = withRole(
      staff,
      ElementRole.keySignature,
    ).map((element) => element.bounds.right).reduce((a, b) => a > b ? a : b);
    final dots = staff.elements.whereType<GlyphElement>().singleWhere(
      (element) => element.glyph == NotationGlyphs.repeatDots,
    );
    final strokes = withRole(staff, ElementRole.barline)
        .whereType<LineElement>()
        .where((element) => element.bounds.left < dots.bounds.left);
    final note = withRole(staff, ElementRole.notehead).single;
    expect(strokes, hasLength(2));
    for (final stroke in strokes) {
      expect(stroke.bounds.left, greaterThan(signature));
    }
    expect(note.bounds.left, greaterThan(dots.bounds.right));
  });

  test('a repeat that ends where the next begins has one thick stroke', () {
    final staff = engrave(
      '<measure number="1">${attributesXml()}$whole$backward</measure>\n'
      '<measure number="2">$forward$whole$backward</measure>',
    ).systems.single.staves.single;
    final boundary = staff.elements
        .whereType<GlyphElement>()
        .where((element) => element.glyph == NotationGlyphs.repeatDots)
        .take(2)
        .toList();
    final strokes = withRole(staff, ElementRole.barline)
        .whereType<LineElement>()
        .where(
          (element) =>
              element.bounds.left > boundary.first.bounds.left &&
              element.bounds.right < boundary.last.bounds.right,
        );
    // The two signs share the stroke in the middle: thin, thick, thin.
    expect(
      {for (final stroke in strokes) stroke.from.dx.toStringAsFixed(3)},
      hasLength(3),
    );
  });

  test('the curves of two voices are bowed away from each other', () {
    const tieStart = '<tie type="start"/>';
    const tieStop = '<tie type="stop"/>';
    String half(String pitch, int voice, String ties, String slur) => noteXml(
      pitch,
      type: 'half',
      duration: 8,
      voice: voice,
      ties: ties,
      notations: '<slur number="$voice" type="$slur"/>',
    );
    final staff = engrave(
      '<measure number="1">${attributesXml()}'
      '${half('F4', 1, tieStart, 'start')}${half('F4', 1, tieStop, 'stop')}'
      '<backup><duration>16</duration></backup>'
      '${half('A3', 2, tieStart, 'start')}${half('A3', 2, tieStop, 'stop')}'
      '</measure>',
    ).systems.single.staves.single;
    final curves = staff.elements.whereType<CurveElement>().toList();
    expect(curves, hasLength(4));
    for (final curve in curves) {
      final voice = (curve.source! as Spanner).start.voice;
      expect(
        curve.control1.dy,
        voice == 1 ? lessThan(curve.start.dy) : greaterThan(curve.start.dy),
        reason: '${curve.role} of voice $voice',
      );
    }
  });

  test('a tie over a system break is bowed one way on both systems', () {
    // The second voice enters after the break, so the first half of the tie
    // has the staff to itself and the other has not.
    final whole = noteXml('F4', type: 'whole', duration: 16);
    final built = engrave(
      '<measure number="1">${attributesXml()}'
      '${noteXml('F4', type: 'half', duration: 8)}'
      '${noteXml('F4', type: 'half', duration: 8, stem: 'up', ties: '<tie type="start"/>')}'
      '</measure>'
      '<measure number="2">'
      '${noteXml('F4', type: 'half', duration: 8, stem: 'up', ties: '<tie type="stop"/>')}'
      '${noteXml('F4', type: 'half', duration: 8)}'
      '<backup><duration>16</duration></backup>'
      '${whole.replaceFirst('<step>F', '<step>A').replaceFirst('<octave>4', '<octave>3').replaceFirst('<voice>1', '<voice>2')}'
      '</measure>',
      perSystem: 1,
    );
    for (final system in built.systems) {
      final tie = withRole(
        system.staves.single,
        ElementRole.tie,
      ).whereType<CurveElement>().single;
      expect(tie.control1.dy, lessThan(tie.start.dy));
    }
  });

  test('the beams of thirty-seconds leave their stems to be seen', () {
    String beams(String state) => [
      for (var level = 1; level <= 3; level++)
        '<beam number="$level">$state</beam>',
    ].join();
    const pitches = ['E5', 'C6', 'A5', 'D5'];
    final notes = [
      for (final (index, pitch) in pitches.indexed)
        noteXml(
          pitch,
          type: '32nd',
          duration: 1,
          stem: 'up',
          beams: beams(
            index == 0
                ? 'begin'
                : index == pitches.length - 1
                ? 'end'
                : 'continue',
          ),
        ),
    ].join();
    final staff = engrave(
      '<measure number="1">'
      '${attributesXml().replaceFirst('>4</divisions>', '>8</divisions>')}'
      '$notes</measure>',
    ).systems.single.staves.single;
    final drawn = withRole(staff, ElementRole.beam).whereType<BeamElement>();
    expect(drawn, hasLength(3));
    for (final head in withRole(staff, ElementRole.notehead)) {
      final x = head.bounds.right;
      for (final beam in drawn) {
        final t = ((x - beam.left.dx) / (beam.right.dx - beam.left.dx)).clamp(
          0.0,
          1.0,
        );
        final y = beam.left.dy + (beam.right.dy - beam.left.dy) * t;
        expect(
          head.bounds.top - (y + beam.thickness / 2),
          greaterThan(0.4),
          reason: 'no stem between the beam and the notehead',
        );
      }
    }
  });

  test('a beam crosses the stem of a bass note rather than going round it', () {
    // Three voices of a guitar: the middle one is beamed, and the note held
    // under it has its stem down as well.
    const pitches = ['G4', 'D4', 'G4', 'B4'];
    String eighths(int voice) => [
      for (final (index, pitch) in pitches.indexed)
        noteXml(
          pitch,
          type: 'eighth',
          duration: 2,
          voice: voice,
          stem: 'down',
          beams:
              '<beam number="1">${switch (index) {
                0 => 'begin',
                3 => 'end',
                _ => 'continue',
              }}</beam>',
        ),
    ].join();
    final staff = engrave(
      '<measure number="1">${attributesXml()}'
      '${noteXml('D6', type: 'half', duration: 8, stem: 'up')}'
      '<backup><duration>8</duration></backup>${eighths(2)}'
      '<backup><duration>8</duration></backup>'
      '${noteXml('D3', type: 'half', duration: 8, voice: 3, stem: 'down')}'
      '${noteXml('A3', type: 'half', duration: 8, voice: 3, chord: true)}'
      '</measure>',
    ).systems.single.staves.single;
    final beam = withRole(
      staff,
      ElementRole.beam,
    ).whereType<BeamElement>().single;
    Iterable<LayoutElement> ofBass(ElementRole role) => withRole(
      staff,
      role,
    ).where((element) => (element.owner! as Chord).voice == 3);
    final bassHeads = [
      for (final head in ofBass(ElementRole.notehead)) head.bounds,
    ]..sort((a, b) => a.bottom.compareTo(b.bottom));
    final bassStem = ofBass(ElementRole.stem).single.bounds;
    // Under both of the notes held with it, and no further.
    expect(
      beam.left.dy - beam.thickness / 2,
      greaterThan(bassHeads.last.bottom),
    );
    expect(beam.bounds.bottom, lessThan(bassStem.bottom));
  });

  group('a rest beside another voice', () {
    String rest(int voice, String type, int duration, {int dots = 0}) =>
        '<note><rest/><duration>$duration</duration><voice>$voice</voice>'
        '<type>$type</type>${'<dot/>' * dots}</note>';
    const back = '<backup><duration>16</duration></backup>';
    StaffLayout staffOf(String voices) => engrave(
      '<measure number="1">${attributesXml()}$voices</measure>',
    ).systems.single.staves.single;

    test('stands under the notes when it is in the lower voice', () {
      final staff = staffOf(
        '${noteXml('E5', type: 'half', duration: 8, stem: 'up')}'
        '${noteXml('D5', type: 'half', duration: 8, stem: 'up')}$back'
        '${rest(2, 'quarter', 4)}${rest(2, 'quarter', 4)}'
        '${rest(2, 'half', 8)}',
      );
      final heads = withRole(staff, ElementRole.notehead).toList();
      final rests = withRole(staff, ElementRole.rest).toList();
      expect(
        rests.first.bounds.top - heads.first.bounds.bottom,
        greaterThan(0.5),
      );
      expect(
        rests.last.bounds.top - heads.last.bounds.bottom,
        greaterThan(0.5),
      );
    });

    test('stands over the notes when it is in the upper voice', () {
      final staff = staffOf(
        '${rest(1, 'whole', 16)}$back'
        '${noteXml('C5', type: 'whole', duration: 16, voice: 2, stem: 'down')}',
      );
      final head = withRole(staff, ElementRole.notehead).single;
      final drawn = withRole(staff, ElementRole.rest).single;
      expect(head.bounds.top - drawn.bounds.bottom, greaterThan(0.5));
    });

    test('clears the notes it is centred between when it fills the measure', () {
      final staff = staffOf(
        '${[
          for (final pitch in ['E5', 'B4', 'E5', 'D5']) noteXml(pitch, stem: 'up'),
        ].join()}'
        '$back${restMeasureXml.replaceFirst('<voice>1', '<voice>2')}',
      );
      final lowest = withRole(
        staff,
        ElementRole.notehead,
      ).map((element) => element.bounds.bottom).reduce((a, b) => a > b ? a : b);
      expect(
        withRole(staff, ElementRole.rest).single.bounds.top,
        greaterThan(lowest),
      );
    });

    test('stays between the voices around it', () {
      final staff = staffOf(
        '${noteXml('G4', type: 'whole', duration: 16, stem: 'up')}$back'
        '${rest(2, 'eighth', 2)}'
        '<backup><duration>2</duration></backup>'
        '${noteXml('G3', type: 'half', duration: 8, voice: 3, stem: 'down')}',
      );
      final heads = [
        for (final head in withRole(staff, ElementRole.notehead)) head.bounds,
      ]..sort((a, b) => a.top.compareTo(b.top));
      final drawn = withRole(staff, ElementRole.rest).single.bounds;
      expect(drawn.top, greaterThan(heads.first.bottom));
      expect(drawn.bottom, lessThan(heads.last.top));
    });

    test('brings its own line when it hangs off the staff', () {
      final staff = staffOf(
        '${noteXml('C4', type: 'whole', duration: 16, stem: 'up')}'
        '$back${rest(2, 'whole', 16)}',
      );
      final drawn = withRole(staff, ElementRole.rest).single as GlyphElement;
      expect(drawn.glyph, NotationGlyphs.wholeRestWithLine);
    });

    test('goes past a beam instead of drawing its stems out', () {
      String beamed(String pitch, String state) => noteXml(
        pitch,
        type: 'eighth',
        duration: 2,
        voice: 2,
        stem: 'down',
        beams: '<beam number="1">$state</beam>',
      );
      final notes = '${beamed('C4', 'begin')}${beamed('A4', 'end')}';
      const backOverNotes = '<backup><duration>4</duration></backup>';
      double beamOf(StaffLayout staff) => withRole(
        staff,
        ElementRole.beam,
      ).single.bounds.bottom;

      final alone = staffOf(notes);
      final staff = staffOf(
        '$notes$backOverNotes${rest(3, 'eighth', 2)}${rest(3, 'eighth', 2)}',
      );
      expect(beamOf(staff), closeTo(beamOf(alone), 0.01));

      final stems = withRole(staff, ElementRole.stem).toList();
      final rests = withRole(staff, ElementRole.rest).toList();
      expect(rests, hasLength(2));
      for (final (index, drawn) in rests.indexed) {
        expect(drawn.bounds.top, greaterThan(stems[index].bounds.bottom));
      }
    });

    test('takes its dot along', () {
      final staff = staffOf(
        '${noteXml('C4', type: 'whole', duration: 16, stem: 'up')}$back'
        '${rest(2, 'eighth', 3, dots: 1)}',
      );
      final drawn = withRole(staff, ElementRole.rest).single.bounds;
      final dot = withRole(staff, ElementRole.augmentationDot).single.bounds;
      expect(dot.center.dy, inInclusiveRange(drawn.top, drawn.bottom));
    });
  });
}
