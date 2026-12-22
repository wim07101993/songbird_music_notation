import 'package:flutter_test/flutter_test.dart';
import 'package:songbird_music_notation/songbird_music_notation.dart';
import 'package:songbird_smufl/songbird_smufl.dart';

import 'support/showcase.dart';
import 'support/snippet.dart';

/// What a note is written with besides its head on its line: the size it is
/// drawn at, the parentheses round it, and the small signs that tell a player
/// how to reach it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadShowcase);

  StaffLayout staffOf(String measures, {double width = 80}) =>
      LayoutEngine(
            font: font,
          )
          .layout(scoreOfMeasures(measures), width: width)
          .systems
          .single
          .staves
          .single;

  List<GlyphElement> glyphsOf(StaffLayout staff, ElementRole role) =>
      staff.elements
          .whereType<GlyphElement>()
          .where((element) => element.role == role)
          .toList()
        ..sort((a, b) => a.origin.dx.compareTo(b.origin.dx));

  group('a cue-size note', () {
    late StaffLayout staff;

    setUp(() {
      // The size is written on the type of the note. A `<cue/>` element says
      // something else — that the note is not played — and most files that
      // want a small note do not carry one.
      staff = staffOf('''
<measure number="1">${attributesXml()}
  ${noteXml('C5')}
  ${noteXml('D5', size: 'cue')}
  ${noteXml('E5', size: 'cue')}
  ${noteXml('F5')}
</measure>
''');
    });

    test('is drawn small, head and stem', () {
      final cue = const EngravingStyle().cueNoteScale;
      expect(cue, lessThan(1));
      expect(
        glyphsOf(staff, ElementRole.notehead).map((head) => head.scale),
        [1, cue, cue, 1],
      );

      final stems =
          staff.elements
              .whereType<LineElement>()
              .where((element) => element.role == ElementRole.stem)
              .toList()
            ..sort((a, b) => a.from.dx.compareTo(b.from.dx));
      double lengthOf(LineElement stem) => (stem.to.dy - stem.from.dy).abs();
      expect(lengthOf(stems[1]), lessThan(lengthOf(stems[0])));
      expect(lengthOf(stems[2]), lessThan(lengthOf(stems[3])));
    });

    test('still stands on the line its pitch asks for', () {
      final heads = glyphsOf(staff, ElementRole.notehead);
      // C5 is the third space of a treble staff, and each note is a step up.
      expect(heads.map((head) => head.origin.dy), [
        for (var position = 5; position <= 8; position++)
          staff.geometry.yForStaffPosition(position),
      ]);
    });
  });

  group('a note in parentheses', () {
    test('has one on each side of its head', () {
      final staff = staffOf('''
<measure number="1">${attributesXml()}
  ${noteXml('B4', type: 'whole', duration: 16, notehead: '<notehead parentheses="yes">normal</notehead>')}
</measure>
''');
      final head = glyphsOf(staff, ElementRole.notehead).single;
      final [open, close] = glyphsOf(staff, ElementRole.parenthesis);
      expect(open.glyph, SmuflGlyphs.noteheadParenthesisLeft);
      expect(close.glyph, SmuflGlyphs.noteheadParenthesisRight);

      // On the note's own line, and hugging it without touching.
      expect(open.origin.dy, head.origin.dy);
      expect(close.origin.dy, head.origin.dy);
      expect(open.bounds.right, lessThan(head.bounds.left));
      expect(open.bounds.right, greaterThan(head.bounds.left - 0.3));
      expect(close.bounds.left, greaterThan(head.bounds.right));
      expect(close.bounds.left, lessThan(head.bounds.right + 0.3));

      // They belong to the note: a click on one selects it.
      expect(open.source, same(head.source));
      expect(close.source, same(head.source));
    });

    test('keeps its accidental and its dot outside them', () {
      final staff = staffOf('''
<measure number="1">${attributesXml()}
  ${noteXml('C#5', type: 'half', duration: 12, dots: 1, accidental: '<accidental>sharp</accidental>', notehead: '<notehead parentheses="yes">normal</notehead>')}
  ${noteXml('D5')}
</measure>
''');
      final [open, close] = glyphsOf(staff, ElementRole.parenthesis);
      final sharp = glyphsOf(staff, ElementRole.accidental).single;
      final dot = glyphsOf(staff, ElementRole.augmentationDot).single;
      expect(sharp.bounds.right, lessThanOrEqualTo(open.bounds.left));
      expect(dot.bounds.left, greaterThanOrEqualTo(close.bounds.right));
    });

    test('is given the room for them', () {
      // Without it the opening parenthesis of a note at the head of a
      // measure is drawn through the barline before it.
      String measure(String notehead) =>
          '''
<measure number="1">${attributesXml()}
  ${noteXml('B4', notehead: notehead)}${noteXml('B4', notehead: notehead)}
  ${noteXml('B4', notehead: notehead)}${noteXml('B4', notehead: notehead)}
</measure>
''';
      double natural(String notehead) =>
          LayoutEngine(
                font: font,
              )
              .layout(scoreOfMeasures(measure(notehead)), width: 400)
              .systems
              .single
              .width;
      expect(
        natural('<notehead parentheses="yes">normal</notehead>'),
        greaterThan(natural('')),
      );
    });
  });

  test('an accidental in parentheses is drawn between the two of them', () {
    final staff = staffOf('''
<measure number="1">${attributesXml()}
  ${noteXml('Bb4', type: 'whole', duration: 16, accidental: '<accidental parentheses="yes">flat</accidental>')}
</measure>
''');
    final head = glyphsOf(staff, ElementRole.notehead).single;
    final [open, flat, close] = glyphsOf(staff, ElementRole.accidental);
    expect(open.glyph, SmuflGlyphs.accidentalParensLeft);
    expect(flat.glyph, SmuflGlyphs.accidentalFlat);
    expect(close.glyph, SmuflGlyphs.accidentalParensRight);
    for (final sign in [open, flat, close]) {
      expect(sign.origin.dy, head.origin.dy);
    }
    // In a row, none on top of the next, and all of it before the note.
    expect(open.origin.dx, lessThan(flat.origin.dx));
    expect(flat.origin.dx, lessThan(close.origin.dx));
    expect(
      close.origin.dx + metrics.advanceWidth(close.glyph),
      lessThanOrEqualTo(head.bounds.left),
    );
  });

  group('how a guitarist is told to play a note', () {
    String technical(String children) => '<technical>$children</technical>';

    test('is drawn from the music font, over the note', () {
      final staff = staffOf('''
<measure number="1">${attributesXml()}
  ${noteXml('E5', type: 'whole', duration: 16, notations: technical('<fingering>2</fingering><pluck>m</pluck><string>3</string>'))}
</measure>
''');
      final head = glyphsOf(staff, ElementRole.notehead).single;
      final signs = glyphsOf(staff, ElementRole.technique);
      expect(signs.map((sign) => sign.glyph).toSet(), {
        SmuflGlyphs.fingering2,
        SmuflGlyphs.fingeringMLower,
        SmuflGlyphs.guitarString3,
      });

      final top = staff.geometry.lineY(staff.geometry.lineCount);
      final centre = head.bounds.center.dx;
      for (final sign in signs) {
        expect(sign.bounds.bottom, lessThan(top));
        expect(sign.bounds.bottom, lessThan(head.bounds.top));
        // To within the bearing the font gives each figure.
        expect(sign.bounds.center.dx, closeTo(centre, 0.1));
        expect(sign.source, same(head.source));
      }
    });

    test('is stacked, the string nearest the note and the hand last', () {
      final staff = staffOf('''
<measure number="1">${attributesXml()}
  ${noteXml('E5', type: 'whole', duration: 16, notations: technical('<harmonic><natural/></harmonic><fingering>2</fingering><pluck>m</pluck><string>3</string>'))}
</measure>
''');
      final signs =
          staff.elements
              .whereType<GlyphElement>()
              .where((element) => element.role == ElementRole.technique)
              .toList()
            // From the staff outwards.
            ..sort((a, b) => b.bounds.bottom.compareTo(a.bounds.bottom));
      expect(signs.map((sign) => sign.glyph), [
        SmuflGlyphs.stringsHarmonic,
        SmuflGlyphs.guitarString3,
        SmuflGlyphs.fingering2,
        SmuflGlyphs.fingeringMLower,
      ]);
      for (var i = 1; i < signs.length; i++) {
        expect(
          signs[i].bounds.bottom,
          lessThan(signs[i - 1].bounds.top),
          reason: '${signs[i].glyph} stands clear of ${signs[i - 1].glyph}',
        );
      }
    });

    test('is written for each note of a chord', () {
      final staff = staffOf('''
<measure number="1">${attributesXml()}
  ${noteXml('C4', type: 'whole', duration: 16, notations: technical('<fingering>3</fingering>'))}
  ${noteXml('E4', type: 'whole', duration: 16, chord: true, notations: technical('<fingering>2</fingering>'))}
  ${noteXml('G4', type: 'whole', duration: 16, chord: true, notations: technical('<fingering>0</fingering>'))}
</measure>
''');
      final signs =
          staff.elements
              .whereType<GlyphElement>()
              .where((element) => element.role == ElementRole.technique)
              .toList()
            ..sort((a, b) => b.bounds.bottom.compareTo(a.bounds.bottom));
      // Read as the chord is: the lowest figure for the lowest note.
      expect(signs.map((sign) => sign.glyph), [
        SmuflGlyphs.fingering3,
        SmuflGlyphs.fingering2,
        SmuflGlyphs.fingering0,
      ]);
    });

    test('goes under the staff for the lower of two voices', () {
      final staff = staffOf('''
<measure number="1">${attributesXml()}
  ${noteXml('E5', type: 'whole', duration: 16, notations: technical('<pluck>a</pluck>'))}
  <backup><duration>16</duration></backup>
  ${noteXml('A3', type: 'whole', duration: 16, voice: 2, notations: technical('<pluck>p</pluck>'))}
</measure>
''');
      final signs = {
        for (final sign in glyphsOf(staff, ElementRole.technique))
          sign.glyph: sign,
      };
      final top = staff.geometry.lineY(staff.geometry.lineCount);
      final bottom = staff.geometry.lineY(1);
      expect(signs[SmuflGlyphs.fingeringALower]!.bounds.bottom, lessThan(top));
      expect(
        signs[SmuflGlyphs.fingeringPLower]!.bounds.top,
        greaterThan(bottom),
      );
    });

    test('is set as text where the font has no sign for it', () {
      final staff = staffOf('''
<measure number="1">${attributesXml()}
  ${noteXml('E5', type: 'whole', duration: 16, notations: technical('<fingering>2-3</fingering>'))}
</measure>
''');
      final words = staff.elements.whereType<TextElement>().where(
        (element) => element.role == ElementRole.technique,
      );
      expect(words.single.text, '2-3');
    });

    test('is left to the numbers on a tablature staff', () {
      final staff = staffOf('''
<measure number="1">
  <attributes><divisions>4</divisions>
    <time><beats>4</beats><beat-type>4</beat-type></time>
    <clef><sign>TAB</sign><line>5</line></clef>
    <staff-details><staff-lines>6</staff-lines></staff-details>
  </attributes>
  ${noteXml('E4', type: 'whole', duration: 16, notations: technical('<string>1</string><fret>0</fret><fingering>2</fingering>'))}
</measure>
''');
      expect(
        staff.elements.where((e) => e.role == ElementRole.technique),
        isEmpty,
      );
    });
  });

  group('the hook of a sixteenth after a dotted eighth', () {
    String beam(String state, {int number = 1}) =>
        '<beam number="$number">$state</beam>';

    List<BeamElement> beamsOf(String first, String second, String stem) =>
        staffOf('''
<measure number="1">
  <attributes><divisions>4</divisions>
    <time><beats>2</beats><beat-type>4</beat-type></time>
    <clef><sign>G</sign><line>2</line></clef>
  </attributes>
  ${noteXml(first, type: 'eighth', duration: 3, dots: 1, stem: stem, beams: beam('begin'))}
  ${noteXml(second, type: '16th', duration: 1, stem: stem, beams: '${beam('end')}${beam('backward hook', number: 2)}')}
  ${noteXml('C5')}
</measure>
''').elements.whereType<BeamElement>().toList();

    double slopeOf(BeamElement beam) =>
        (beam.right.dy - beam.left.dy) / (beam.right.dx - beam.left.dx);

    for (final (first, second, stem) in const [
      ('E4', 'B4', 'up'),
      ('B4', 'E4', 'up'),
      ('E5', 'A5', 'down'),
      ('A5', 'E5', 'down'),
    ]) {
      test('runs parallel to its beam, from $first to $second', () {
        final beams = beamsOf(first, second, stem)
          ..sort(
            (a, b) =>
                (b.right.dx - b.left.dx).compareTo(a.right.dx - a.left.dx),
          );
        final [main, hook] = beams;
        // The run is steep enough for a hook sloped the other way to show.
        expect(slopeOf(main).abs(), greaterThan(0.05));
        expect(slopeOf(hook), closeTo(slopeOf(main), 0.0001));

        // It reaches back from the sixteenth's stem, a beam's thickness and
        // a gap inside the main beam all the way along.
        expect(hook.right.dx, closeTo(main.right.dx, 0.0001));
        expect(hook.left.dx, lessThan(hook.right.dx));
        expect(
          hook.left.dy -
              main.left.dy -
              slopeOf(main) * (hook.left.dx - main.left.dx),
          closeTo(hook.right.dy - main.right.dy, 0.0001),
        );
      });
    }
  });

  test('the showcase carries each of them', () {
    final staves = showcaseStaves().toList();
    final roles = {
      for (final staff in staves)
        for (final element in staff.elements) element.role,
    };
    expect(roles, contains(ElementRole.parenthesis));
    expect(roles, contains(ElementRole.technique));
    expect(
      staves.expand(
        (staff) => staff.elements.whereType<GlyphElement>().where(
          (element) =>
              element.role == ElementRole.notehead &&
              element.scale == const EngravingStyle().cueNoteScale,
        ),
      ),
      hasLength(3),
    );
  });
}
