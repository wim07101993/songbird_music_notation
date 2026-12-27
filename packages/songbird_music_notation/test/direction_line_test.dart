import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:songbird_music_notation/songbird_music_notation.dart';
import 'package:songbird_score/songbird_score.dart';
import 'package:songbird_smufl/songbird_smufl.dart';

import 'support/showcase.dart';
import 'support/snippet.dart';

/// The lines a file writes as two directions, a start and a stop: the reach
/// of an 8va, and the bracket after a barré.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadShowcase);

  const fourNotes = ['C5', 'D5', 'E5', 'F5'];
  String octaveShift(String type, {int size = 8}) =>
      '''
<direction><direction-type>
  <octave-shift type="$type" size="$size"/>
</direction-type></direction>''';

  Iterable<GlyphElement> noteheadsIn(StaffLayout staff, MeasureSlot slot) =>
      staff.elements.whereType<GlyphElement>().where(
        (element) =>
            element.role == ElementRole.notehead &&
            element.origin.dx >= slot.left &&
            element.origin.dx < slot.right,
      );

  List<LineElement> linesOf(StaffLayout staff, ElementRole role) => staff
      .elements
      .whereType<LineElement>()
      .where((element) => element.role == role)
      .toList();

  group('an 8va', () {
    late ScoreLayout built;
    late StaffLayout staff;

    setUp(() {
      // The same four notes twice, the first time under the line.
      built = LayoutEngine(font: font).layout(
        scoreOfMeasures('''
<measure number="1">${attributesXml()}
  ${octaveShift('down')}
  ${fourNotes.map(noteXml).join()}
  ${octaveShift('stop')}
</measure>
<measure number="2">${fourNotes.map(noteXml).join()}</measure>
'''),
        width: 120,
      );
      staff = built.systems.single.staves.single;
    });

    test('is drawn as its sign, a dashed line and a hook', () {
      final sign = staff.elements.whereType<GlyphElement>().singleWhere(
        (element) => element.role == ElementRole.octaveLine,
      );
      expect(sign.glyph, SmuflGlyphs.ottavaAlta);

      final strokes = linesOf(staff, ElementRole.octaveLine);
      final line = strokes.singleWhere((stroke) => stroke.dashLength != null);
      final hook = strokes.singleWhere((stroke) => stroke.dashLength == null);

      // From the sign to the end of the measure the stop is written in, and
      // level all the way.
      final first = built.systems.single.measures.first;
      expect(line.from.dy, line.to.dy);
      expect(line.from.dx, greaterThanOrEqualTo(sign.bounds.right));
      expect(line.to.dx, closeTo(first.musicRight, 0.01));

      // The hook hangs from the end of the line, towards the staff.
      expect(hook.from.dx, closeTo(line.to.dx, 0.01));
      expect(hook.to.dx, hook.from.dx);
      expect(hook.to.dy, greaterThan(hook.from.dy));
    });

    test('stands over the staff, clear of the notes under it', () {
      final top = staff.geometry.lineY(staff.geometry.lineCount);
      final first = built.systems.single.measures.first;
      final highest = noteheadsIn(
        staff,
        first,
      ).map((head) => head.bounds.top).reduce((a, b) => a < b ? a : b);
      for (final element in staff.elements) {
        if (element.role != ElementRole.octaveLine) continue;
        expect(element.bounds.bottom, lessThan(top));
        expect(element.bounds.bottom, lessThan(highest));
      }
    });

    test('writes the notes under it an octave lower than they sound', () {
      // A file gives each note the pitch it sounds at. Drawn there with the
      // line over it as well, the passage would read an octave too high.
      final slots = built.systems.single.measures;
      final under = noteheadsIn(staff, slots[0]).map((h) => h.origin.dy);
      final after = noteheadsIn(staff, slots[1]).map((h) => h.origin.dy);
      expect(under, hasLength(4));
      // Seven steps of the staff, at half a space each.
      expect(under, [for (final y in after) closeTo(y + 3.5, 0.001)]);
    });

    test('is the octave a click under it asks for', () {
      // What is clicked is the line of the staff a note will be drawn on, so
      // the note asked for is the one that is drawn there: an octave above
      // what the clef alone would make of it.
      final system = built.systems.single;
      Pitch? clicked(MeasureSlot slot) => resolvePointer(
        layout: built,
        point: Offset(
          system.left + slot.musicLeft + 0.5,
          staff.pageY(staff.geometry.yForStaffPosition(4)),
        ),
      )?.pitch;
      expect(clicked(system.measures[0]), const Pitch(Step.b, 5));
      expect(clicked(system.measures[1]), const Pitch(Step.b, 4));
    });
  });

  test('an 8vb runs under the staff and lifts the notes on to it', () {
    final built = LayoutEngine(font: font).layout(
      scoreOfMeasures('''
<measure number="1">${attributesXml()}
  ${octaveShift('up')}
  ${fourNotes.map(noteXml).join()}
  ${octaveShift('stop')}
</measure>
<measure number="2">${fourNotes.map(noteXml).join()}</measure>
'''),
      width: 120,
    );
    final staff = built.systems.single.staves.single;
    final slots = built.systems.single.measures;

    final sign = staff.elements.whereType<GlyphElement>().singleWhere(
      (element) => element.role == ElementRole.octaveLine,
    );
    expect(sign.glyph, SmuflGlyphs.ottavaBassaVb);
    expect(sign.bounds.top, greaterThan(staff.geometry.lineY(1)));

    final hook = staff.elements.whereType<LineElement>().singleWhere(
      (stroke) =>
          stroke.role == ElementRole.octaveLine && stroke.dashLength == null,
    );
    expect(hook.to.dy, lessThan(hook.from.dy), reason: 'towards the staff');

    final under = noteheadsIn(staff, slots[0]).map((h) => h.origin.dy);
    final after = noteheadsIn(staff, slots[1]).map((h) => h.origin.dy);
    expect(under, [for (final y in after) closeTo(y - 3.5, 0.001)]);
  });

  test('a 15ma moves the notes two octaves', () {
    final built = LayoutEngine(font: font).layout(
      scoreOfMeasures('''
<measure number="1">${attributesXml()}
  ${octaveShift('down', size: 15)}
  ${fourNotes.map(noteXml).join()}
  ${octaveShift('stop', size: 15)}
</measure>
<measure number="2">${fourNotes.map(noteXml).join()}</measure>
'''),
      width: 120,
    );
    final staff = built.systems.single.staves.single;
    final slots = built.systems.single.measures;
    expect(
      staff.elements.whereType<GlyphElement>().map((e) => e.glyph),
      contains(SmuflGlyphs.quindicesimaAlta),
    );
    final under = noteheadsIn(staff, slots[0]).map((h) => h.origin.dy);
    final after = noteheadsIn(staff, slots[1]).map((h) => h.origin.dy);
    expect(under, [for (final y in after) closeTo(y + 7, 0.001)]);
  });

  test('a line stopped in mid measure ends before the next note', () {
    final built = LayoutEngine(font: font).layout(
      scoreOfMeasures('''
<measure number="1">${attributesXml()}
  ${octaveShift('down')}
  ${noteXml('C5')}${noteXml('D5')}
  ${octaveShift('stop')}
  ${noteXml('E5')}${noteXml('F5')}
</measure>
'''),
      width: 80,
    );
    final staff = built.systems.single.staves.single;
    final slot = built.systems.single.measures.single;
    final line = staff.elements.whereType<LineElement>().singleWhere(
      (stroke) =>
          stroke.role == ElementRole.octaveLine && stroke.dashLength != null,
    );
    expect(line.to.dx, greaterThan(slot.xFor(Fraction(1, 4))));
    expect(line.to.dx, lessThan(slot.xFor(Fraction(1, 2))));

    // And only the first two notes are under it.
    final heads = noteheadsIn(staff, slot).toList()
      ..sort((a, b) => a.origin.dx.compareTo(b.origin.dx));
    final ys = heads.map((head) => head.origin.dy).toList();
    // C and D an octave down sit below E and F, which rise from there.
    expect(ys[0], greaterThan(ys[2]));
    expect(ys[1], greaterThan(ys[2]));
    expect(ys[3], lessThan(ys[2]));
  });

  test('a line running on to the next system is picked up there', () {
    final built = LayoutEngine(font: font).layout(
      scoreOfMeasures('''
<measure number="1">${attributesXml()}
  ${octaveShift('down')}
  ${fourNotes.map(noteXml).join()}
</measure>
<measure number="2"><print new-system="yes"/>
  ${fourNotes.map(noteXml).join()}
  ${octaveShift('stop')}
</measure>
'''),
      width: 120,
    );
    expect(built.systems, hasLength(2));

    // Where it begins it has its sign and runs to the edge of the page, with
    // no hook: it has not ended.
    final first = built.systems.first.staves.single;
    expect(
      first.elements.whereType<GlyphElement>().map((e) => e.glyph),
      contains(SmuflGlyphs.ottavaAlta),
    );
    final firstStrokes = linesOf(first, ElementRole.octaveLine);
    expect(firstStrokes, hasLength(1));
    expect(firstStrokes.single.to.dx, closeTo(built.systems.first.width, 0.01));

    // Where it carries on it has the bare figure, and is hooked at its end.
    final second = built.systems.last.staves.single;
    final glyphs = second.elements.whereType<GlyphElement>().map(
      (e) => e.glyph,
    );
    expect(glyphs, contains(SmuflGlyphs.ottava));
    expect(glyphs, isNot(contains(SmuflGlyphs.ottavaAlta)));
    final secondStrokes = linesOf(second, ElementRole.octaveLine);
    expect(secondStrokes, hasLength(2));
    final figure = second.elements.whereType<GlyphElement>().singleWhere(
      (element) => element.role == ElementRole.octaveLine,
    );
    final clef = second.elements.firstWhere(
      (element) => element.role == ElementRole.clef,
    );
    expect(figure.bounds.left, greaterThan(clef.bounds.right));

    // And the notes of both systems are under it.
    final lower = noteheadsIn(first, built.systems.first.measures.single);
    final upper = noteheadsIn(second, built.systems.last.measures.single);
    expect(
      lower.map((h) => h.origin.dy.toStringAsFixed(3)).toSet(),
      upper.map((h) => h.origin.dy.toStringAsFixed(3)).toSet(),
    );
  });

  test(
    'a dynamic stands clear of an 8vb running on from the system before',
    () {
      // The line is drawn first on the system it carries on to, under the
      // music. A dynamic under the same notes was set where it would have been
      // without the line, which is through it.
      final built = LayoutEngine(font: font).layout(
        scoreOfMeasures('''
<measure number="1">${attributesXml(clef: 'F', line: 4)}
  <direction placement="below"><direction-type>
    <octave-shift type="up" size="8"/>
  </direction-type></direction>
  ${['C3', 'D3', 'E3', 'F3'].map(noteXml).join()}
</measure>
<measure number="2"><print new-system="yes"/>
  <direction placement="below"><direction-type>
    <dynamics><p/></dynamics>
  </direction-type></direction>
  ${['C3', 'D3', 'E3', 'F3'].map(noteXml).join()}
  ${octaveShift('stop')}
</measure>
'''),
        width: 120,
      );
      expect(built.systems, hasLength(2));
      final second = built.systems.last.staves.single;
      final dynamic = second.elements
          .singleWhere((element) => element.role == ElementRole.dynamics)
          .bounds;
      final line = second.elements
          .where((element) => element.role == ElementRole.octaveLine)
          .toList();
      expect(line, isNotEmpty);
      for (final part in line) {
        expect(
          dynamic.overlaps(part.bounds),
          isFalse,
          reason: 'the dynamic at $dynamic is on the line at ${part.bounds}',
        );
      }
    },
  );

  test('an 8va belongs to the staff it is written over', () {
    // Everything else a keyboard part says is gathered on to its outer
    // staves. An 8va says how to read the notes of one hand, and printed
    // over the other it says that of the wrong notes.
    final part = Part(id: 'P1', name: 'Piano');
    final measure = Measure(number: '1');
    measure.attributes
      ..time = TimeSignature.simple(4, 4)
      ..staves = 2
      ..clefs[1] = Clef.treble
      ..clefs[2] = Clef.bass;
    measure
      ..add(
        Direction(
          position: Fraction.zero,
          staff: 2,
          types: const [OctaveShiftDirection(OctaveShiftType.down)],
        ),
      )
      ..add(
        Direction(
          position: Fraction.one,
          staff: 2,
          types: const [OctaveShiftDirection(OctaveShiftType.stop)],
        ),
      );
    for (var staff = 1; staff <= 2; staff++) {
      measure.add(
        Chord(
          position: Fraction.zero,
          staff: staff,
          rhythm: const RhythmicDuration(NoteType.whole),
          notes: [Note(pitch: Pitch.parse('C4'))],
        ),
      );
    }
    part.measures.add(measure);

    final staves = LayoutEngine(
      font: font,
    ).layout(Score(parts: [part]), width: 80).systems.single.staves;
    bool hasLine(StaffLayout staff) =>
        staff.elements.any((e) => e.role == ElementRole.octaveLine);
    expect(hasLine(staves[0]), isFalse);
    expect(hasLine(staves[1]), isTrue);

    // Middle C in the bass clef is a ledger line above the staff; an octave
    // lower it is the second space.
    final head = staves[1].elements.whereType<GlyphElement>().singleWhere(
      (element) => element.role == ElementRole.notehead,
    );
    expect(head.origin.dy, staves[1].geometry.yForStaffPosition(3));
  });

  group('the bracket after a barré', () {
    late ScoreLayout built;
    late StaffLayout staff;

    setUp(() {
      built = LayoutEngine(font: font).layout(
        scoreOfMeasures('''
<measure number="1">${attributesXml()}
  <direction placement="above">
    <direction-type><words>C III</words></direction-type>
    <direction-type>
      <bracket type="start" number="1" line-end="none" line-type="dashed"/>
    </direction-type>
  </direction>
  ${fourNotes.map(noteXml).join()}
  <direction placement="above">
    <direction-type>
      <bracket type="stop" number="1" line-end="down"/>
    </direction-type>
  </direction>
</measure>
<measure number="2">${fourNotes.map(noteXml).join()}</measure>
'''),
        width: 120,
      );
      staff = built.systems.single.staves.single;
    });

    test('is a dashed line from the end of the words to the stop', () {
      final words = staff.elements.whereType<TextElement>().singleWhere(
        (element) => element.text == 'C III',
      );
      final line = linesOf(
        staff,
        ElementRole.directionLine,
      ).singleWhere((stroke) => stroke.from.dy == stroke.to.dy);
      expect(line.dashLength, isNotNull);
      expect(line.from.dx, greaterThanOrEqualTo(words.bounds.right));
      expect(line.from.dx, lessThan(words.bounds.right + 1));
      expect(
        line.to.dx,
        closeTo(built.systems.single.measures.first.musicRight, 0.01),
      );
      // Beside the words, not over or under them.
      expect(line.from.dy, greaterThan(words.bounds.top));
      expect(line.from.dy, lessThan(words.bounds.bottom));
    });

    test('ends in the hook its stop asked for, down towards the notes', () {
      final strokes = linesOf(staff, ElementRole.directionLine);
      final line = strokes.singleWhere(
        (stroke) => stroke.from.dy == stroke.to.dy,
      );
      // One hook: the start asked for none.
      final hook = strokes.singleWhere(
        (stroke) => stroke.from.dx == stroke.to.dx,
      );
      expect(hook.from.dx, closeTo(line.to.dx, 0.01));
      expect(hook.from.dy, line.to.dy);
      expect(hook.to.dy, greaterThan(hook.from.dy));
      // And it stops short of the music it points at.
      final top = staff.geometry.lineY(staff.geometry.lineCount);
      expect(hook.to.dy, lessThan(top));
    });
  });

  group('pairing a start with its stop', () {
    Part partOf(List<List<MusicalEvent>> measures) {
      final part = Part(id: 'P1', name: 'Guitar');
      for (final (index, events) in measures.indexed) {
        part.measures.add(Measure(number: '${index + 1}', events: events));
      }
      return part;
    }

    Chord quarter(int beat) => Chord(
      position: Fraction(beat, 4),
      rhythm: const RhythmicDuration(NoteType.quarter),
      notes: [Note(pitch: Pitch.parse('C5'))],
    );

    Direction shift(OctaveShiftType type, Fraction position) => Direction(
      position: position,
      types: [OctaveShiftDirection(type)],
    );

    test('a stop at the head of a measure closes the measure before', () {
      // Nothing of the new measure is under the line, and the hook belongs
      // in front of the barline rather than after it.
      final spans = DirectionSpans(
        partOf([
          [shift(OctaveShiftType.down, Fraction.zero), quarter(0)],
          [shift(OctaveShiftType.stop, Fraction.zero), quarter(0)],
        ]),
      );
      final span = spans.all.single;
      expect(span.endMeasure, 0);
      expect(span.endPosition, isNull);
      expect(span.covers(0, Fraction(3, 4)), isTrue);
      expect(span.covers(1, Fraction.zero), isFalse);
    });

    test('only the notes between the two are moved', () {
      final before = quarter(0);
      final under = quarter(1);
      final after = quarter(3);
      final spans = DirectionSpans(
        partOf([
          [
            before,
            shift(OctaveShiftType.down, Fraction(1, 4)),
            under,
            shift(OctaveShiftType.stop, Fraction(1, 2)),
            after,
          ],
        ]),
      );
      expect(spans.octavesWrittenBelowSounding(before), 0);
      expect(spans.octavesWrittenBelowSounding(under), 1);
      expect(spans.octavesWrittenBelowSounding(after), 0);
    });

    test('a line nothing closes runs to the end of the part', () {
      final last = quarter(0);
      final spans = DirectionSpans(
        partOf([
          [shift(OctaveShiftType.up, Fraction.zero), quarter(0)],
          [last],
        ]),
      );
      expect(spans.all.single.endMeasure, isNull);
      expect(spans.octavesWrittenBelowSounding(last), -1);
    });

    test('a line on one staff is not ended by one begun on the other', () {
      // Both number 1, which a file may do: it writes the upper staff to
      // the end of the measure, line and all, before it starts on the lower
      // one. In the order they sound the lower line begins while the upper
      // is still running, and it was taken for the next line of that staff.
      Chord quarterOn(int staff, int beat) => Chord(
        position: Fraction(beat, 4),
        staff: staff,
        rhythm: const RhythmicDuration(NoteType.quarter),
        notes: [Note(pitch: Pitch.parse('C5'))],
      );
      Direction shiftOn(int staff, OctaveShiftType type, int beat) => Direction(
        position: Fraction(beat, 4),
        staff: staff,
        types: [OctaveShiftDirection(type)],
      );
      final upper = [for (var beat = 0; beat < 4; beat++) quarterOn(1, beat)];
      final lower = [for (var beat = 0; beat < 4; beat++) quarterOn(2, beat)];
      final spans = DirectionSpans(
        partOf([
          [
            shiftOn(1, OctaveShiftType.down, 0),
            ...upper,
            shiftOn(1, OctaveShiftType.stop, 4),
            ...lower.take(2),
            shiftOn(2, OctaveShiftType.up, 2),
            ...lower.skip(2),
            shiftOn(2, OctaveShiftType.stop, 4),
          ],
        ]),
      );
      expect(spans.all, hasLength(2));
      expect(upper.map(spans.octavesWrittenBelowSounding), [1, 1, 1, 1]);
      expect(lower.map(spans.octavesWrittenBelowSounding), [0, 0, -1, -1]);
      for (final span in spans.all) {
        expect(span.stop, isNotNull);
        expect(span.stop!.staff, span.staff);
      }
    });

    test('a direction that only closes a line prints nothing itself', () {
      final stop = shift(OctaveShiftType.stop, Fraction.one);
      final start = shift(OctaveShiftType.down, Fraction.zero);
      final spans = DirectionSpans(
        partOf([
          [start, quarter(0), stop],
        ]),
      );
      expect(spans.onlyCloses(stop), isTrue);
      expect(spans.onlyCloses(start), isFalse);
    });
  });

  test('the showcase carries one of each', () {
    final roles = {
      for (final staff in showcaseStaves())
        for (final element in staff.elements) element.role,
    };
    expect(roles, contains(ElementRole.octaveLine));
    expect(roles, contains(ElementRole.directionLine));
  });

  test('an 8va written between two notes starts over the first it moves', () {
    // A file sets the sign back from the note it is written after: here by
    // one division, so that it stands a sixteenth before the second note.
    String withSign({required bool setBack}) =>
        '''
<measure number="1">${attributesXml()}
  ${noteXml('E5')}
  <direction><direction-type><octave-shift type="down" size="8"/></direction-type>
    ${setBack ? '<offset>-1</offset>' : ''}</direction>
  ${noteXml('E6')}${noteXml('E6')}${noteXml('E6')}
</measure>''';

    (GlyphElement, List<GlyphElement>) signAndHeads(String measures) {
      final built = LayoutEngine(
        font: font,
      ).layout(scoreOfMeasures(measures), width: 80);
      final staff = built.systems.single.staves.single;
      final sign = staff.elements.whereType<GlyphElement>().singleWhere(
        (element) => element.role == ElementRole.octaveLine,
      );
      final heads = noteheadsIn(
        staff,
        built.systems.single.measures.single,
      ).toList()..sort((a, b) => a.origin.dx.compareTo(b.origin.dx));
      return (sign, heads);
    }

    final (sign, heads) = signAndHeads(withSign(setBack: true));
    final (plainSign, _) = signAndHeads(withSign(setBack: false));
    // All four are written on one line, and only the last three are moved
    // there by the 8va: the sign is over the first of those, not over the
    // note before it.
    expect(heads, hasLength(4));
    expect(sign.origin.dx, closeTo(heads[1].origin.dx, 0.01));
    expect(sign.origin.dx, closeTo(plainSign.origin.dx, 0.01));
  });

  test('an 8va written after the last note of a measure '
      'is not over that note', () {
    // Set back from the first note of the next measure, the sign is written
    // in this one after its last note. There is no note here for it to
    // stand over, and it was put over the last one, which it does not move.
    final built = LayoutEngine(font: font).layout(
      scoreOfMeasures('''
<measure number="1">${attributesXml()}
  ${noteXml('E5')}${noteXml('E5')}${noteXml('E5')}${noteXml('E5')}
  <direction><direction-type><octave-shift type="down" size="8"/></direction-type>
    <offset>-1</offset></direction>
</measure>
<measure number="2">
  ${noteXml('E6', type: 'whole', duration: 16)}
  <direction><direction-type><octave-shift type="stop" size="8"/></direction-type></direction>
</measure>'''),
      width: 80,
    );
    final system = built.systems.single;
    final staff = system.staves.single;
    final sign = staff.elements.whereType<GlyphElement>().singleWhere(
      (element) => element.role == ElementRole.octaveLine,
    );
    final lastOfTheFirst = noteheadsIn(
      staff,
      system.measures.first,
    ).map((head) => head.bounds.right).reduce(math.max);
    expect(sign.bounds.left, greaterThanOrEqualTo(lastOfTheFirst));
    expect(
      sign.bounds.left,
      lessThanOrEqualTo(
        noteheadsIn(staff, system.measures.last).single.origin.dx,
      ),
    );
  });
}
