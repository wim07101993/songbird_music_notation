import 'package:flutter_test/flutter_test.dart';
import 'package:songbird_music_notation/songbird_music_notation.dart';
import 'package:songbird_score/songbird_score.dart';
import 'package:songbird_smufl/songbird_smufl.dart';

import 'support/showcase.dart';
import 'support/snippet.dart';

/// The bars of rest a player's part writes as one: a heavy bar across the
/// measure and the number of measures it stands for over the top.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadShowcase);

  const multipleRest = '<measure-style><multiple-rest>';
  String restOf(int length) => attributesXml(
    more: '$multipleRest$length</multiple-rest></measure-style>',
  );
  final notes = ['C5', 'D5', 'E5', 'F5'].map(noteXml).join();

  /// The numbers printed over the multi-measure rests of [staff], from left
  /// to right.
  List<int> countsOver(StaffLayout staff) {
    final digits =
        staff.elements
            .whereType<GlyphElement>()
            .where((element) => element.role == ElementRole.rest)
            .where((element) => _digitOf(element.glyph) != null)
            .toList()
          ..sort((a, b) => a.origin.dx.compareTo(b.origin.dx));
    final counts = <int>[];
    double? right;
    for (final digit in digits) {
      final value = _digitOf(digit.glyph)!;
      // The digits of one number stand against each other.
      if (right != null && digit.origin.dx - right < 0.2) {
        counts.last = counts.last * 10 + value;
      } else {
        counts.add(value);
      }
      right = digit.origin.dx + metrics.advanceWidth(digit.glyph) * digit.scale;
    }
    return counts;
  }

  List<LineElement> restStrokesOf(StaffLayout staff) => staff.elements
      .whereType<LineElement>()
      .where((element) => element.role == ElementRole.rest)
      .toList();

  group('four measures of rest written as one', () {
    late ScoreLayout built;
    late SystemLayout system;
    late StaffLayout staff;

    setUp(() {
      built = LayoutEngine(font: font).layout(
        scoreOfMeasures('''
<measure number="1">${restOf(4)}$restMeasureXml</measure>
<measure number="2">$restMeasureXml</measure>
<measure number="3">$restMeasureXml</measure>
<measure number="4">$restMeasureXml</measure>
<measure number="5">$notes</measure>
'''),
        width: 120,
      );
      system = built.systems.single;
      staff = system.staves.single;
    });

    test('are a heavy bar on the middle line, closed at each end', () {
      final strokes = restStrokesOf(staff);
      final bar = strokes.singleWhere((s) => s.from.dy == s.to.dy);
      final ends = strokes.where((s) => s.from.dx == s.to.dx).toList();

      expect(bar.from.dy, staff.geometry.middle);
      expect(bar.thickness, font.engraving.hBarThickness);
      expect(bar.to.dx - bar.from.dx, greaterThan(4));
      // Inside its measure: after what the measure opens with, and with
      // white before the barline.
      final slot = system.measures.first;
      expect(bar.from.dx, greaterThanOrEqualTo(slot.musicLeft));
      expect(bar.to.dx, lessThan(slot.right));

      expect(ends, hasLength(2));
      expect(
        ends.map((end) => end.from.dx).toSet(),
        {bar.from.dx, bar.to.dx},
      );
      for (final end in ends) {
        // From the second line to the fourth.
        expect(end.from.dy, staff.geometry.middle - 1);
        expect(end.to.dy, staff.geometry.middle + 1);
      }
    });

    test('carry their number over the staff, in the middle of the bar', () {
      expect(countsOver(staff), [4]);
      final digit = staff.elements.whereType<GlyphElement>().singleWhere(
        (element) =>
            element.role == ElementRole.rest &&
            element.glyph == SmuflGlyphs.timeSig4,
      );
      final bar = restStrokesOf(staff).singleWhere(
        (s) => s.from.dy == s.to.dy,
      );
      final top = staff.geometry.lineY(staff.geometry.lineCount);
      expect(digit.bounds.bottom, lessThan(top));
      expect(digit.bounds.bottom, greaterThan(top - 1.5));
      expect(
        digit.bounds.center.dx,
        closeTo((bar.from.dx + bar.to.dx) / 2, 0.1),
      );
    });

    test('are drawn instead of the rests, not as well as them', () {
      final glyphs = staff.elements.whereType<GlyphElement>().map(
        (element) => element.glyph,
      );
      expect(glyphs, isNot(contains(SmuflGlyphs.restWhole)));
    });

    test('take the room of one measure', () {
      final slots = system.measures;
      expect(slots, hasLength(5));
      expect(slots[0].width, greaterThan(8));
      for (final hidden in slots.sublist(1, 4)) {
        expect(hidden.width, 0);
        expect(hidden.left, slots[0].right);
      }
      expect(slots[4].left, slots[0].right);
      expect(slots[4].width, greaterThan(8));
    });

    test('have one barline after them, not four', () {
      final barlines = staff.elements
          .whereType<LineElement>()
          .where((element) => element.role == ElementRole.barline)
          .map((line) => line.from.dx.toStringAsFixed(2))
          .toSet();
      // The one that closes the rest and the one that closes the system.
      expect(barlines, hasLength(2));
    });

    test('leave the next measure its own number', () {
      final numbers = [
        for (final element in system.elements.whereType<TextElement>())
          if (element.role == ElementRole.measureNumber) element.text,
        for (final element in staff.elements.whereType<TextElement>())
          if (element.role == ElementRole.measureNumber) element.text,
      ];
      for (final hidden in const ['2', '3', '4']) {
        expect(numbers, isNot(contains(hidden)));
      }
    });
  });

  test('a longer rest is numbered in as many digits as it takes', () {
    final staff = LayoutEngine(font: font)
        .layout(
          scoreOfMeasures('''
<measure number="1">${restOf(12)}$restMeasureXml</measure>
${[for (var number = 2; number <= 12; number++) '<measure number="$number">$restMeasureXml</measure>'].join()}
<measure number="13">$notes</measure>
'''),
          width: 120,
        )
        .systems
        .single
        .staves
        .single;
    expect(countsOver(staff), [12]);
  });

  test('a rest is not broken over two systems', () {
    // However narrow the page: the measures under the bar are not printed,
    // and a system cannot begin with one of them.
    final built = LayoutEngine(font: font).layout(
      scoreOfMeasures('''
<measure number="1">${attributesXml()}$notes</measure>
<measure number="2">${restOf(3)}$restMeasureXml</measure>
<measure number="3">$restMeasureXml</measure>
<measure number="4">$restMeasureXml</measure>
<measure number="5">$notes</measure>
<measure number="6">$notes</measure>
'''),
      width: 50,
    );
    expect(built.systems.length, greaterThan(1));
    for (final system in built.systems) {
      expect(system.measures.first.index, isNot(anyOf(2, 3)));
      expect(system.measures.first.width, greaterThan(0));
    }
    expect(
      [for (final system in built.systems) ...countsOver(system.staves.single)],
      [3],
    );
  });

  group('a rest is only as long as there is nothing to print in it', () {
    List<int> countsOf(String measures) => countsOver(
      LayoutEngine(font: font)
          .layout(scoreOfMeasures(measures), width: 200)
          .systems
          .single
          .staves
          .single,
    );

    test('it ends where the playing begins again', () {
      // Said to be four long, with a note in the third.
      expect(
        countsOf('''
<measure number="1">${restOf(4)}$restMeasureXml</measure>
<measure number="2">$restMeasureXml</measure>
<measure number="3">$notes</measure>
<measure number="4">$restMeasureXml</measure>
'''),
        [2],
      );
    });

    test('it ends at a change of key', () {
      expect(
        countsOf('''
<measure number="1">${restOf(4)}$restMeasureXml</measure>
<measure number="2">$restMeasureXml</measure>
<measure number="3">
  <attributes><key><fifths>2</fifths></key></attributes>$restMeasureXml
</measure>
<measure number="4">$restMeasureXml</measure>
'''),
        [2],
      );
    });

    test('it ends at a tempo or a rehearsal mark', () {
      expect(
        countsOf('''
<measure number="1">${restOf(4)}$restMeasureXml</measure>
<measure number="2">$restMeasureXml</measure>
<measure number="3">$restMeasureXml</measure>
<measure number="4">
  <direction placement="above">
    <direction-type><rehearsal>B</rehearsal></direction-type>
  </direction>$restMeasureXml
</measure>
'''),
        [3],
      );
    });

    test('it ends at a double bar or a repeat', () {
      expect(
        countsOf('''
<measure number="1">${restOf(4)}$restMeasureXml</measure>
<measure number="2">$restMeasureXml
  <barline location="right"><bar-style>light-light</bar-style></barline>
</measure>
<measure number="3">$restMeasureXml</measure>
<measure number="4">$restMeasureXml</measure>
'''),
        [2],
      );
    });

    test('a single measure of rest stays a measure of rest', () {
      final staff = LayoutEngine(font: font)
          .layout(
            scoreOfMeasures('''
<measure number="1">${restOf(4)}$restMeasureXml</measure>
<measure number="2">$notes</measure>
'''),
            width: 120,
          )
          .systems
          .single
          .staves
          .single;
      expect(countsOver(staff), isEmpty);
      expect(restStrokesOf(staff), isEmpty);
      expect(
        staff.elements.whereType<GlyphElement>().map((e) => e.glyph),
        contains(SmuflGlyphs.restWhole),
      );
    });

    test('it ends at a rest with a fermata over it', () {
      // The one measure the players hold is the one they have to see, and
      // the bar of a multi-measure rest has no place for a fermata.
      const held = '''
<note><rest measure="yes"/><duration>16</duration><voice>1</voice>
  <notations><fermata type="upright"/></notations></note>''';
      final staff = LayoutEngine(font: font)
          .layout(
            scoreOfMeasures('''
<measure number="1">${restOf(4)}$restMeasureXml</measure>
<measure number="2">$restMeasureXml</measure>
<measure number="3">$held</measure>
<measure number="4">$restMeasureXml</measure>
'''),
            width: 200,
          )
          .systems
          .single
          .staves
          .single;
      expect(countsOver(staff), [2]);
      expect(
        staff.elements.where((e) => e.role == ElementRole.fermata),
        hasLength(1),
      );
    });

    test('it is found in a second block of attributes', () {
      // A file may state the key and the metre in one block at the head of
      // a measure, and that the measure begins a rest in the next.
      expect(
        countsOf('''
<measure number="1">${attributesXml()}
  <attributes>${multipleRest}3</multiple-rest></measure-style></attributes>
  $restMeasureXml</measure>
<measure number="2">$restMeasureXml</measure>
<measure number="3">$restMeasureXml</measure>
'''),
        [3],
      );
    });

    test('a measure with notes in it is never hidden', () {
      // A file that says "two" over a measure someone plays in is wrong
      // about the two, not about the notes.
      expect(
        countsOf('''
<measure number="1">${restOf(2)}$notes</measure>
<measure number="2">$restMeasureXml</measure>
'''),
        isEmpty,
      );
    });
  });

  test('a point past the end of a line that ends in such a rest '
      'is in the measure the bar is drawn in', () {
    final system = LayoutEngine(font: font)
        .layout(
          scoreOfMeasures('''
<measure number="1">${attributesXml()}$notes</measure>
<measure number="2">
  <attributes>${multipleRest}3</multiple-rest></measure-style></attributes>
  $restMeasureXml</measure>
<measure number="3">$restMeasureXml</measure>
<measure number="4">$restMeasureXml</measure>
'''),
          width: 120,
        )
        .systems
        .single;
    // Not the last of the three, which is not printed and has no width.
    final past = system.measureAtX(system.left + system.width + 5);
    expect(past!.index, 1);
  });

  test('the measures of a score are hidden only where every part rests', () {
    Part partOf(String id, {required bool playsInSecond}) {
      final part = Part(id: id, name: id);
      for (var number = 1; number <= 3; number++) {
        final measure = Measure(number: '$number');
        if (number == 1) {
          measure.attributes
            ..time = TimeSignature.simple(4, 4)
            ..clefs[1] = Clef.treble
            ..measureStyles.add(const MeasureStyle(multipleRest: 3));
        }
        if (number == 2 && playsInSecond) {
          measure.add(
            Chord(
              position: Fraction.zero,
              rhythm: const RhythmicDuration(NoteType.whole),
              notes: [Note(pitch: Pitch.parse('C5'))],
            ),
          );
        } else {
          measure.add(Rest.wholeMeasure(measureDuration: Fraction.one));
        }
        part.measures.add(measure);
      }
      return part;
    }

    List<List<int>> countsOf(Score score) => [
      for (final staff in LayoutEngine(
        font: font,
      ).layout(score, width: 200).systems.single.staves)
        countsOver(staff),
    ];

    // The measures of a score line up down the page: one part cannot print
    // one bar where the part beside it prints three.
    expect(
      countsOf(
        Score(
          parts: [
            partOf('P1', playsInSecond: false),
            partOf('P2', playsInSecond: true),
          ],
        ),
      ),
      [<int>[], <int>[]],
    );
    expect(
      countsOf(
        Score(
          parts: [
            partOf('P1', playsInSecond: false),
            partOf('P2', playsInSecond: false),
          ],
        ),
      ),
      [
        [3],
        [3],
      ],
    );
  });

  test('the showcase rests for two measures in every part', () {
    final resting = wide.systems.single.staves.map(countsOver).toList();
    expect(resting, hasLength(5));
    expect(resting, everyElement([2]));
  });
}

int? _digitOf(SmuflGlyph glyph) {
  for (var digit = 0; digit <= 9; digit++) {
    if (glyph == NotationGlyphs.timeSignatureDigit(digit)) return digit;
  }
  return null;
}
