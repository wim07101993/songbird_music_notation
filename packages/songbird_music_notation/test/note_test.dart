import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:songbird_music_notation/songbird_music_notation.dart';
import 'package:songbird_score/songbird_score.dart';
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
      // A measure of four notes on a page with room to spare, so that it is
      // as wide as the notes ask for and no wider.
      double widthOfMeasureWith(String notehead) => LayoutEngine(font: font)
          .layout(
            scoreOfMeasures('''
<measure number="1">${attributesXml()}
  ${noteXml('B4', notehead: notehead)}${noteXml('B4', notehead: notehead)}
  ${noteXml('B4', notehead: notehead)}${noteXml('B4', notehead: notehead)}
</measure>
'''),
            width: 400,
          )
          .systems
          .single
          .width;
      expect(
        widthOfMeasureWith('<notehead parentheses="yes">normal</notehead>'),
        greaterThan(widthOfMeasureWith('')),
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

  for (final (sharp, flat, which) in [
    ('', ' parentheses="yes"', 'nearer the notes'),
    (' parentheses="yes"', '', 'further from them'),
  ]) {
    test('an accidental in parentheses keeps clear of the one $which', () {
      // A second apart, so the two cannot stand one above the other: the
      // flat of the upper note is next to the notes and the sharp before
      // it. Each was set back by its own width for every column nearer the
      // notes, which only works while they are all as wide as each other.
      final staff = staffOf('''
<measure number="1">${attributesXml()}
  ${noteXml('C#5', type: 'whole', duration: 16, accidental: '<accidental$sharp>sharp</accidental>')}
  ${noteXml('Eb5', type: 'whole', duration: 16, chord: true, accidental: '<accidental$flat>flat</accidental>')}
</measure>
''');
      final heads = glyphsOf(staff, ElementRole.notehead);
      final signs = glyphsOf(staff, ElementRole.accidental);
      expect(signs, hasLength(4));
      final outer = signs
          .where((sign) => (sign.source! as Accidental).type.name == 'sharp')
          .map((sign) => sign.bounds)
          .reduce((a, b) => a.expandToInclude(b));
      final inner = signs
          .where((sign) => (sign.source! as Accidental).type.name == 'flat')
          .map((sign) => sign.bounds)
          .reduce((a, b) => a.expandToInclude(b));
      // One after the other with the white there is between any two, and
      // the nearer one just before the notes.
      expect(outer.right, lessThan(inner.left));
      expect(inner.left - outer.right, lessThan(0.5));
      expect(inner.right, lessThan(heads.first.bounds.left));
      expect(heads.first.bounds.left - inner.right, lessThan(0.5));
    });
  }

  group('how a guitarist is told to play a note', () {
    String technical(String children) => '<technical>$children</technical>';

    test('is drawn from the music font', () {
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
      for (final sign in signs) {
        expect(sign.source, same(head.source));
      }
    });

    test('has its string and the hand that plucks it over the note', () {
      final staff = staffOf('''
<measure number="1">${attributesXml()}
  ${noteXml('E5', type: 'whole', duration: 16, notations: technical('<fingering>2</fingering><pluck>m</pluck><string>3</string>'))}
</measure>
''');
      final head = glyphsOf(staff, ElementRole.notehead).single;
      final top = staff.geometry.lineY(staff.geometry.lineCount);
      final centre = head.bounds.center.dx;
      for (final glyph in [
        SmuflGlyphs.fingeringMLower,
        SmuflGlyphs.guitarString3,
      ]) {
        final sign = glyphsOf(
          staff,
          ElementRole.technique,
        ).singleWhere((sign) => sign.glyph == glyph);
        expect(sign.bounds.bottom, lessThan(top));
        expect(sign.bounds.bottom, lessThan(head.bounds.top));
        // To within the bearing the font gives each figure.
        expect(sign.bounds.center.dx, closeTo(centre, 0.1));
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
              // The finger that stops the note is not one of the stack: it
              // is written at the notehead.
              .where((element) => element.glyph != SmuflGlyphs.fingering2)
              .toList()
            // From the staff outwards.
            ..sort((a, b) => b.bounds.bottom.compareTo(a.bounds.bottom));
      expect(signs.map((sign) => sign.glyph), [
        SmuflGlyphs.stringsHarmonic,
        SmuflGlyphs.guitarString3,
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
      // Where the number it stands for would be: ending before the notehead.
      final head = glyphsOf(staff, ElementRole.notehead).single;
      expect(words.single.alignment, TextAlignment.right);
      expect(words.single.origin.dx, lessThan(head.bounds.left));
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

  test('how a chord is to be played is written over it', () {
    // A down-bow, an up-bow and a snapped string: said of the note as a
    // whole, they were read from the file and kept, and nothing was drawn.
    String played(String how) => noteXml(
      'A4',
      notations: '<technical><$how/></technical>',
    );
    final staff = staffOf('''
<measure number="1">${attributesXml()}
  ${played('down-bow')}${played('up-bow')}${played('snap-pizzicato')}
  ${noteXml('A4')}
</measure>
''');
    final heads = glyphsOf(staff, ElementRole.notehead);
    final signs = glyphsOf(staff, ElementRole.technique);
    expect(signs.map((sign) => sign.glyph), [
      SmuflGlyphs.stringsDownBow,
      SmuflGlyphs.stringsUpBow,
      SmuflGlyphs.pluckedSnapPizzicatoAbove,
    ]);
    for (final (index, sign) in signs.indexed) {
      final head = heads[index].bounds;
      expect(sign.bounds.center.dx, closeTo(head.center.dx, 0.05));
      // Over the staff, which the notes are inside.
      expect(sign.bounds.bottom, lessThan(staff.geometry.lineY(5)));
    }
  });

  group('the finger that stops a note', () {
    String finger(String number) =>
        '<technical><fingering>$number</fingering></technical>';

    GlyphElement numberOn(StaffLayout staff, GlyphElement head) => glyphsOf(
      staff,
      ElementRole.technique,
    ).singleWhere((number) => identical(number.source, head.source));

    // Not far from it, either: nearer than the number is wide.
    void expectJustBefore(GlyphElement number, double edge) {
      expect(number.bounds.right, lessThanOrEqualTo(edge));
      expect(edge - number.bounds.right, lessThan(0.7));
    }

    for (final (pitch, stem) in [('F4', 'up'), ('C5', 'down')]) {
      test('is written before its notehead under a stem $stem', () {
        final staff = staffOf('''
<measure number="1">${attributesXml()}
  ${noteXml(pitch, type: 'half', duration: 8, notations: finger('2'))}
  ${noteXml(pitch, type: 'half', duration: 8)}
</measure>
''');
        final head = glyphsOf(staff, ElementRole.notehead).first;
        final number = numberOn(staff, head);
        expect(number.glyph, SmuflGlyphs.fingering2);
        expectJustBefore(number, head.bounds.left);
        // Level with the head, and so nowhere near the far end of the stem.
        expect(number.bounds.center.dy, closeTo(head.origin.dy, 0.05));
      });
    }

    test('is written at its own note of a chord', () {
      final staff = staffOf('''
<measure number="1">${attributesXml()}
  ${noteXml('F4', notations: finger('1'))}
  ${noteXml('A4', chord: true, notations: finger('2'))}
  ${noteXml('C5', chord: true, notations: finger('4'))}
  ${noteXml('F4', type: 'half', duration: 8, dots: 1)}
</measure>
''');
      final heads = glyphsOf(staff, ElementRole.notehead).take(3).toList()
        // From the bottom of the chord up.
        ..sort((a, b) => b.origin.dy.compareTo(a.origin.dy));
      final numbers = [for (final head in heads) numberOn(staff, head)];
      expect(numbers.map((number) => number.glyph), [
        SmuflGlyphs.fingering1,
        SmuflGlyphs.fingering2,
        SmuflGlyphs.fingering4,
      ]);
      for (var i = 0; i < heads.length; i++) {
        expectJustBefore(numbers[i], heads[i].bounds.left);
        expect(
          numbers[i].bounds.center.dy,
          closeTo(heads[i].origin.dy, 0.05),
        );
      }
      // One above the other, each to be read on its own.
      for (var i = 1; i < numbers.length; i++) {
        expect(
          numbers[i].bounds.bottom,
          lessThanOrEqualTo(numbers[i - 1].bounds.top),
        );
      }
    });

    test('is written before the accidental of a note that has one', () {
      final staff = staffOf('''
<measure number="1">${attributesXml()}
  ${noteXml('F#4', type: 'whole', duration: 16, accidental: '<accidental>sharp</accidental>', notations: finger('3'))}
</measure>
''');
      final head = glyphsOf(staff, ElementRole.notehead).single;
      final sharp = glyphsOf(staff, ElementRole.accidental).single;
      final number = numberOn(staff, head);
      expectJustBefore(number, sharp.bounds.left);
      expect(sharp.bounds.right, lessThanOrEqualTo(head.bounds.left));
      expect(number.bounds.center.dy, closeTo(head.origin.dy, 0.05));
    });

    test('stands clear of the ledger line of a note off the staff', () {
      final staff = staffOf('''
<measure number="1">${attributesXml()}
  ${noteXml('A3', type: 'whole', duration: 16, notations: finger('3'))}
</measure>
''');
      final head = glyphsOf(staff, ElementRole.notehead).single;
      final ledgers = staff.elements.whereType<LineElement>().where(
        (line) => line.role == ElementRole.ledgerLine,
      );
      expect(ledgers, isNotEmpty);
      final number = numberOn(staff, head);
      for (final ledger in ledgers) {
        expect(number.bounds.right, lessThan(ledger.bounds.left));
      }
    });

    test('of a grace note is beside that grace note, '
        'not before the one in front of it', () {
      // Two grace notes on one line, the second with a sharp. Its number
      // goes before the sharp, where the first grace note is; taken for
      // something of the same chord, that sent the number on to the left of
      // it, in front of the first one's own number.
      String grace(String finger, {String sharp = ''}) =>
          '''
<note><grace/><pitch><step>A</step>${sharp.isEmpty ? '' : '<alter>1</alter>'}
  <octave>4</octave></pitch><voice>1</voice><type>16th</type>$sharp
  <notations><technical><fingering>$finger</fingering></technical></notations>
</note>''';
      final staff = staffOf('''
<measure number="1">${attributesXml()}
  ${noteXml('G4')}
  ${grace('1')}${grace('2', sharp: '<accidental>sharp</accidental>')}
  ${noteXml('C5')}${noteXml('C5', type: 'half', duration: 8)}
</measure>
''');
      final [first, second] = glyphsOf(
        staff,
        ElementRole.notehead,
      ).where((head) => (head.owner! as Chord).isGrace).toList();
      final sharp = glyphsOf(staff, ElementRole.accidental).single;
      final [one, two] = glyphsOf(staff, ElementRole.technique);
      expect(one.glyph, SmuflGlyphs.fingering1);
      expect(two.glyph, SmuflGlyphs.fingering2);
      // Number, grace note, number, sharp, grace note.
      expect(one.bounds.right, lessThan(first.bounds.left));
      expect(first.bounds.right, lessThan(two.bounds.left));
      expect(two.bounds.right, lessThan(sharp.bounds.left));
      expect(sharp.bounds.right, lessThan(second.bounds.left));
    });

    test('is set beside the number of the note a second below', () {
      final staff = staffOf('''
<measure number="1">${attributesXml()}
  ${noteXml('F4', type: 'whole', duration: 16, notations: finger('1'))}
  ${noteXml('G4', type: 'whole', duration: 16, chord: true, notations: finger('2'))}
</measure>
''');
      final numbers = glyphsOf(staff, ElementRole.technique);
      expect(numbers, hasLength(2));
      expect(numbers.first.bounds.overlaps(numbers.last.bounds), isFalse);
      // The two are too close in height to be one above the other.
      expect(
        numbers.first.bounds.right,
        lessThanOrEqualTo(numbers.last.bounds.left),
      );
      for (final head in glyphsOf(staff, ElementRole.notehead)) {
        for (final number in numbers) {
          expect(number.bounds.overlaps(head.bounds), isFalse);
        }
      }
    });

    // A grace note, which has no length of its own and is drawn before the
    // note after it.
    String grace(String step, int octave) =>
        '<note><grace/>'
        '<pitch><step>$step</step><octave>$octave</octave></pitch>'
        '<voice>1</voice><type>16th</type></note>';

    test('is written between its note and the grace notes before it', () {
      // The run leads into the note, number and all. Laid straight before
      // the head it stands where the number goes, and the number, moved out
      // of its way, ended up over the quarter before.
      final staff = staffOf('''
<measure number="1">${attributesXml()}
  ${noteXml('A4')}
  ${grace('B', 4)}${grace('D', 5)}
  ${noteXml('C5', notations: finger('2'))}
  ${noteXml('A4', type: 'half', duration: 8)}
</measure>
''');
      final heads = glyphsOf(staff, ElementRole.notehead);
      expect(heads, hasLength(5));
      final number = numberOn(staff, heads[3]);
      expectJustBefore(number, heads[3].bounds.left);
      expect(number.bounds.left, greaterThan(heads[2].bounds.right));
      expect(heads[1].bounds.left, greaterThan(heads[0].bounds.right));
    });

    test('keeps to its own note however close the notes before it are', () {
      // Sixteenths on one line, every other one with a grace note before it
      // on that line too, which is level with the number. A number that
      // moves left of whatever it meets is carried back from one note to
      // the next, and is read as the finger of a note it does not belong to.
      final sixteenths = [
        for (var i = 0; i < 8; i++) ...[
          noteXml('G4', type: '16th', duration: 1, notations: finger('1')),
          grace('G', 4),
          noteXml('G4', type: '16th', duration: 1, notations: finger('2')),
        ],
      ].join();
      final staff = staffOf('''
<measure number="1">${attributesXml()}$sixteenths</measure>
''', width: 400);
      final heads = glyphsOf(staff, ElementRole.notehead);
      expect(heads, hasLength(24));
      expect(glyphsOf(staff, ElementRole.technique), hasLength(16));
      for (var i = 0; i < heads.length; i++) {
        if ((heads[i].owner! as Chord).isGrace) continue;
        final number = numberOn(staff, heads[i]);
        expectJustBefore(number, heads[i].bounds.left);
        if (i > 0) {
          expect(number.bounds.left, greaterThan(heads[i - 1].bounds.right));
        }
      }
    });

    test('is given the room it needs between two notes close together', () {
      // Sixteenths, each a second with a finger on both its notes. The two
      // numbers stand side by side, which is more than the white between
      // one sixteenth and the next: spaced for their heads alone, each pair
      // would be written over the chord before it.
      final sixteenths = [
        for (var i = 0; i < 16; i++) ...[
          noteXml('F4', type: '16th', duration: 1, notations: finger('1')),
          noteXml(
            'G4',
            type: '16th',
            duration: 1,
            chord: true,
            notations: finger('2'),
          ),
        ],
      ].join();
      final staff = staffOf('''
<measure number="1">${attributesXml()}$sixteenths</measure>
''', width: 400);
      final heads = glyphsOf(staff, ElementRole.notehead);
      final numbers = glyphsOf(staff, ElementRole.technique);
      expect(heads, hasLength(32));
      expect(numbers, hasLength(32));
      for (var chord = 1; chord < 16; chord++) {
        final before = heads
            .sublist(chord * 2 - 2, chord * 2)
            .map((head) => head.bounds.right)
            .reduce((a, b) => a > b ? a : b);
        for (final number in numbers.sublist(chord * 2, chord * 2 + 2)) {
          expect(number.bounds.left, greaterThan(before));
        }
      }
    });

    test('is written in the white there already is between two notes', () {
      // Quarter notes are set further apart than a number is wide, and a
      // number on each of them moves none of them.
      String quarters(String notations) =>
          '''
<measure number="1">${attributesXml()}
  ${noteXml('F4', notations: notations)}
  ${noteXml('A4', notations: notations)}
  ${noteXml('G4', notations: notations)}
  ${noteXml('B4', notations: notations)}
</measure>
<measure number="2">${noteXml('C5', type: 'whole', duration: 16)}</measure>
''';
      List<double> headsOf(String measures) => [
        for (final head in glyphsOf(
          staffOf(measures, width: 400),
          ElementRole.notehead,
        ))
          head.origin.dx,
      ];
      final plain = headsOf(quarters(''));
      final fingered = headsOf(quarters(finger('3')));
      // The first note of the measure is another matter: its number needs
      // room the barline does not leave it. From there on, nothing moves.
      for (var i = 1; i < 4; i++) {
        expect(
          fingered[i] - fingered[0],
          closeTo(plain[i] - plain[0], 1e-9),
        );
      }
    });

    test('takes no room on a staff of fret numbers', () {
      String tab(String notations) =>
          '''
<measure number="1">
  <attributes><divisions>4</divisions>
    <time><beats>4</beats><beat-type>4</beat-type></time>
    <clef><sign>TAB</sign><line>5</line></clef>
    <staff-details><staff-lines>6</staff-lines></staff-details>
  </attributes>
  ${noteXml('E4', type: 'half', duration: 8, notations: '<technical><string>1</string><fret>0</fret>$notations</technical>')}
  ${noteXml('G4', type: 'half', duration: 8, notations: '<technical><string>1</string><fret>3</fret>$notations</technical>')}
</measure>
''';
      double widthOf(String measures) => LayoutEngine(
        font: font,
      ).layout(scoreOfMeasures(measures), width: 80).systems.single.width;
      expect(
        widthOf(tab('<fingering>2</fingering>')),
        closeTo(widthOf(tab('')), 1e-9),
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

  test('a beam is drawn clear of a grace note among the notes it joins', () {
    // The stem and the flag of another voice are no reason for a beam to
    // move, and with them went those of the little note in its own group.
    String beam(String state) => '<beam number="1">$state</beam>';
    const graceNote =
        '<note><grace/><pitch><step>E</step><octave>5</octave></pitch>'
        '<voice>1</voice><type>eighth</type></note>';
    final score = scoreOfMeasures('''
<measure number="1">${attributesXml()}
${noteXml('G4', type: 'eighth', duration: 2, beams: beam('begin'))}
${noteXml('A4', type: 'eighth', duration: 2, beams: beam('continue'))}
$graceNote
${noteXml('B4', type: 'eighth', duration: 2, beams: beam('continue'))}
${noteXml('A4', type: 'eighth', duration: 2, beams: beam('end'))}
${noteXml('G4', type: 'half', duration: 8)}
</measure>''');
    final staff = LayoutEngine(
      font: font,
    ).layout(score, width: 80).systems.single.staves.single;
    final grace = score.parts.single.measures.single.events
        .whereType<Chord>()
        .singleWhere((chord) => chord.isGrace);
    final beamOfGroup = staff.elements.whereType<BeamElement>().single;
    final ofGrace = staff.elements.where(
      (element) =>
          identical(element.owner, grace) &&
          (element.role == ElementRole.stem ||
              element.role == ElementRole.flag),
    );
    expect(ofGrace, isNotEmpty);
    for (final element in ofGrace) {
      final box = element.bounds;
      // The height of the beam where the grace note stands under it.
      final along =
          (box.center.dx - beamOfGroup.left.dx) /
          (beamOfGroup.right.dx - beamOfGroup.left.dx);
      final beamY =
          beamOfGroup.left.dy +
          (beamOfGroup.right.dy - beamOfGroup.left.dy) * along;
      expect(
        box.top,
        greaterThan(beamY + beamOfGroup.thickness / 2),
        reason: 'the beam runs through the ${element.role.name} of the grace',
      );
    }
  });

  test('a group keeps its beam when two beamed grace notes stand in it', () {
    // The little pair has a beam of its own, which begins and ends while the
    // beam of the group is still running. Taken for the next group of the
    // voice, it left the notes round it with nothing to be joined by, and
    // each of them was printed with a flag.
    String beam(String state) => '<beam number="1">$state</beam>';
    String graceNote(String step, String state) =>
        '''
<note><grace/><pitch><step>$step</step><octave>5</octave></pitch>
  <voice>1</voice><type>16th</type>${beam(state)}</note>''';
    final score = scoreOfMeasures('''
<measure number="1">${attributesXml()}
${noteXml('G4', type: 'eighth', duration: 2, beams: beam('begin'))}
${noteXml('A4', type: 'eighth', duration: 2, beams: beam('continue'))}
${graceNote('D', 'begin')}${graceNote('C', 'end')}
${noteXml('B4', type: 'eighth', duration: 2, beams: beam('continue'))}
${noteXml('A4', type: 'eighth', duration: 2, beams: beam('end'))}
${noteXml('G4', type: 'half', duration: 8)}
</measure>''');
    final staff = LayoutEngine(
      font: font,
    ).layout(score, width: 80).systems.single.staves.single;
    expect(glyphsOf(staff, ElementRole.flag), isEmpty);
    final beams = staff.elements.whereType<BeamElement>().toList();
    expect(
      [for (final beam in beams) (beam.owner! as Chord).isGrace],
      unorderedEquals([true, false]),
    );
    final ofGroup = beams.singleWhere(
      (beam) => !(beam.owner! as Chord).isGrace,
    );
    final stems = [
      for (final element in staff.elements)
        if (element.role == ElementRole.stem &&
            !(element.owner! as Chord).isGrace &&
            (element.owner! as Chord).isBeamed)
          element.bounds.center.dx,
    ]..sort();
    expect(stems, hasLength(4));
    expect(ofGroup.left.dx, closeTo(stems.first, 0.01));
    expect(ofGroup.right.dx, closeTo(stems.last, 0.01));
  });

  test('a note written without a stem has neither stem nor flag', () {
    // The notes of a chant, and the slashes that count the beats of a bar:
    // the head alone is the notation. Beside them a note the file says
    // nothing of, which has both.
    final staff = staffOf('''
<measure number="1">${attributesXml()}
  ${noteXml('A4', type: 'eighth', duration: 2, stem: 'none')}
  ${noteXml('A4', stem: 'none')}
  ${noteXml('A4', type: 'eighth', duration: 2)}
  ${noteXml('A4', type: 'half', duration: 8)}
</measure>
''');
    final heads = glyphsOf(staff, ElementRole.notehead);
    expect(heads, hasLength(4));
    final stems = staff.elements
        .where((element) => element.role == ElementRole.stem)
        .toList();
    final flags = glyphsOf(staff, ElementRole.flag);
    expect(stems.map((stem) => stem.owner), [heads[2].owner, heads[3].owner]);
    expect(flags.map((flag) => flag.owner), [heads[2].owner]);
  });

  test('notes written without stems have no beam either', () {
    // A file may give the beams of notes it writes without stems. The beam
    // was drawn all the same, a stem's length from the heads, with nothing
    // between it and them.
    final staff = staffOf('''
<measure number="1">${attributesXml()}
  ${noteXml('C5', type: 'eighth', duration: 2, stem: 'none', beams: '<beam number="1">begin</beam>')}
  ${noteXml('D5', type: 'eighth', duration: 2, stem: 'none', beams: '<beam number="1">end</beam>')}
  ${noteXml('C5')}
  ${noteXml('C5', type: 'half', duration: 8)}
</measure>
''');
    expect(glyphsOf(staff, ElementRole.notehead), hasLength(4));
    expect(staff.elements.whereType<BeamElement>(), isEmpty);
    expect(glyphsOf(staff, ElementRole.flag), isEmpty);
    expect(
      staff.elements.where((element) => element.role == ElementRole.stem),
      hasLength(2),
    );
  });

  test('a beam is drawn past a note of its group that has no place', () {
    // A note with neither a pitch nor a line to stand on is not drawn. The
    // ends of each beam were counted along the group as it was written and
    // looked up among the notes that were drawn, and the layout failed.
    final measure = Measure(number: '1');
    measure.attributes
      ..time = TimeSignature.simple(2, 4)
      ..clefs[1] = Clef.treble;
    for (final (i, state) in const [
      BeamState.begin,
      BeamState.continueBeam,
      BeamState.end,
    ].indexed) {
      measure.add(
        Chord(
          position: Fraction(i, 8),
          rhythm: const RhythmicDuration(NoteType.eighth),
          notes: [if (i == 1) Note() else Note(pitch: Pitch.parse('C5'))],
          beams: [Beam(level: 1, state: state)],
        ),
      );
    }
    final staff = LayoutEngine(font: font)
        .layout(
          Score(
            parts: [Part(id: 'P1', name: 'Drums')..measures.add(measure)],
          ),
          width: 60,
        )
        .systems
        .single
        .staves
        .single;
    final stems =
        staff.elements
            .whereType<LineElement>()
            .where((element) => element.role == ElementRole.stem)
            .toList()
          ..sort((a, b) => a.from.dx.compareTo(b.from.dx));
    expect(stems, hasLength(2));
    final beam = staff.elements.whereType<BeamElement>().single;
    expect(beam.left.dx, closeTo(stems.first.from.dx, 0.01));
    expect(beam.right.dx, closeTo(stems.last.from.dx, 0.01));
  });

  test('a grace note stands where it would '
      'without the hidden one written after it', () {
    // A hidden note that takes no room is given none when the measure is
    // spaced, and was still counted when the run of grace notes was set
    // back from its note: the one that is printed moved left by it, onto
    // the note before.
    double xOfGraceNote({required bool withHiddenOne}) {
      final measure = Measure(number: '1');
      measure.attributes
        ..time = TimeSignature.simple(2, 4)
        ..clefs[1] = Clef.treble;
      Chord graceNote(String pitch, {bool hidden = false}) => Chord(
        position: Fraction(1, 4),
        rhythm: const RhythmicDuration(NoteType.eighth),
        grace: const GraceInfo(),
        notes: [
          Note(
            pitch: Pitch.parse(pitch),
            printObject: !hidden,
            printSpacing: !hidden,
          ),
        ],
      );
      measure
        ..add(
          Chord(
            position: Fraction.zero,
            rhythm: const RhythmicDuration(NoteType.quarter),
            notes: [Note(pitch: Pitch.parse('C5'))],
          ),
        )
        ..add(graceNote('D5'));
      if (withHiddenOne) measure.add(graceNote('E5', hidden: true));
      measure.add(
        Chord(
          position: Fraction(1, 4),
          rhythm: const RhythmicDuration(NoteType.quarter),
          notes: [Note(pitch: Pitch.parse('F5'))],
        ),
      );
      final staff = LayoutEngine(font: font)
          .layout(
            Score(
              parts: [Part(id: 'P1', name: 'Flute')..measures.add(measure)],
            ),
            width: 60,
          )
          .systems
          .single
          .staves
          .single;
      final heads = glyphsOf(staff, ElementRole.notehead);
      expect(heads, hasLength(3));
      return heads[1].origin.dx;
    }

    expect(
      xOfGraceNote(withHiddenOne: true),
      closeTo(xOfGraceNote(withHiddenOne: false), 0.01),
    );
  });

  test('a flag is given the same room on six lines as on five', () {
    // The last note of the measure is on the middle of the staff and has its
    // stem up. On six lines the middle is a space higher; room was kept for
    // the flag of a stem down, as it would be on five, which reaches half as
    // far, and the flag ended against the barline.
    double whiteAfterTheFlag({required int lines, required String pitch}) {
      final measure = Measure(number: '1');
      measure.attributes
        ..time = TimeSignature.simple(2, 4)
        ..clefs[1] = Clef.treble
        ..staffDetails[allStaves] = StaffDetails(staffLines: lines);
      for (var i = 0; i < 4; i++) {
        measure.add(
          Chord(
            position: Fraction(i, 8),
            rhythm: const RhythmicDuration(NoteType.eighth),
            notes: [Note(pitch: Pitch.parse(pitch))],
          ),
        );
      }
      final staff = LayoutEngine(font: font)
          .layout(
            Score(
              parts: [
                Part(id: 'P1', name: 'Guitar')..measures.add(measure),
              ],
            ),
            width: 80,
          )
          .systems
          .single
          .staves
          .single;
      final flags = glyphsOf(staff, ElementRole.flag);
      expect(
        flags.map((flag) => flag.glyph),
        everyElement(NotationGlyphs.flag(NoteType.eighth, stemUp: true)),
      );
      final barline = staff.elements
          .where((element) => element.role == ElementRole.barline)
          .map((element) => element.bounds.left)
          .reduce(max);
      return barline - flags.last.bounds.right;
    }

    expect(
      whiteAfterTheFlag(lines: 6, pitch: 'C5'),
      closeTo(whiteAfterTheFlag(lines: 5, pitch: 'B4'), 0.01),
    );
  });

  test('the dots of a chord with a second in it are past all of its notes', () {
    // Under an up stem the upper note of a second is drawn to the right of
    // it, and the dots were set from where the chord stands: through that
    // notehead.
    final staff = staffOf('''
<measure number="1">${attributesXml()}
  ${noteXml('F4', type: 'half', duration: 12, dots: 1)}
  ${noteXml('G4', type: 'half', duration: 12, dots: 1, chord: true)}
  ${noteXml('A4')}
</measure>
''');
    final heads = glyphsOf(staff, ElementRole.notehead);
    final dots = glyphsOf(staff, ElementRole.augmentationDot);
    expect(dots, hasLength(2));
    final acrossTheStem = heads[1].bounds;
    expect(acrossTheStem.left, greaterThan(heads[0].bounds.left));
    for (final dot in dots) {
      expect(dot.bounds.left, greaterThan(acrossTheStem.right));
      // And in room of their own, before the note that follows.
      expect(dot.bounds.right, lessThan(heads[2].bounds.left));
    }
  });

  group('a rest', () {
    String rest(
      String type,
      int duration, {
      String placed = '',
      int dots = 0,
    }) =>
        '''
<note><rest>$placed</rest><duration>$duration</duration><voice>1</voice>
  <type>$type</type>${'<dot/>' * dots}</note>''';

    test('of a whole or a half measure hangs from and lies on '
        'the one line of a one-line staff', () {
      // The second line from the top and the middle line are both under a
      // staff of one line, and the rests were drawn down there with a line
      // of their own each.
      final staff = staffOf('''
<measure number="1"><attributes><divisions>4</divisions>
  <time><beats>4</beats><beat-type>4</beat-type></time>
  <clef><sign>percussion</sign></clef>
  <staff-details><staff-lines>1</staff-lines></staff-details></attributes>
  ${rest('whole', 16)}</measure>
<measure number="2">${rest('half', 8)}${rest('half', 8)}</measure>
''');
      final rests = glyphsOf(staff, ElementRole.rest);
      expect(rests.map((rest) => rest.glyph), [
        NotationGlyphs.rest(NoteType.whole),
        NotationGlyphs.rest(NoteType.half),
        NotationGlyphs.rest(NoteType.half),
      ]);
      for (final rest in rests) {
        expect(rest.origin.dy, staff.geometry.lineY(1));
      }
    });

    test('that a file places has its dot beside it', () {
      // The upper of two voices rests above the staff, and its dot stayed in
      // the middle of it.
      final staff = staffOf('''
<measure number="1">${attributesXml()}
  ${rest('quarter', 6, dots: 1, placed: '<display-step>B</display-step><display-octave>5</display-octave>')}
  ${noteXml('C5', type: 'eighth', duration: 2)}${noteXml('C5', type: 'half', duration: 8)}
</measure>''');
      final placed = glyphsOf(staff, ElementRole.rest).single;
      final dot = glyphsOf(staff, ElementRole.augmentationDot).single;
      // B5 is two spaces above the staff.
      expect(placed.bounds.center.dy, lessThan(0));
      expect(dot.bounds.center.dy, greaterThan(placed.bounds.top));
      expect(dot.bounds.center.dy, lessThan(placed.bounds.bottom));
    });
  });

  group('what a file says of the way one note is played', () {
    StaffLayout staffWith(String technical) => staffOf('''
<measure number="1">${attributesXml()}
  ${noteXml('E5', type: 'whole', duration: 16, notations: '<technical>$technical</technical>')}
</measure>
''');

    List<String> wordsOf(StaffLayout staff) => [
      for (final element in staff.elements.whereType<TextElement>())
        if (element.role == ElementRole.technique) element.text,
    ];

    test('is drawn with the sign the font has for it', () {
      // Each was read as far as its name, and nothing was drawn for it.
      const signs = {
        '<hole><hole-closed>yes</hole-closed></hole>':
            SmuflGlyphs.windClosedHole,
        '<hole><hole-closed>no</hole-closed></hole>': SmuflGlyphs.windOpenHole,
        '<hole><hole-closed location="bottom">half</hole-closed></hole>':
            SmuflGlyphs.windHalfClosedHole2,
        '<harmon-mute><harmon-closed>yes</harmon-closed></harmon-mute>':
            SmuflGlyphs.brassHarmonMuteClosed,
        // ignore: missing_whitespace_between_adjacent_strings
        '<harmon-mute><harmon-closed location="right">half</harmon-closed>'
                '</harmon-mute>':
            SmuflGlyphs.brassHarmonMuteStemHalfRight,
        '<handbell>martellato</handbell>': SmuflGlyphs.handbellsMartellato,
        '<handbell>mallet table</handbell>':
            SmuflGlyphs.handbellsMalletBellOnTable,
        '<arrow><arrow-direction>up</arrow-direction></arrow>':
            SmuflGlyphs.arrowBlackUp,
        '<arrow><arrow-direction>northwest</arrow-direction>'
                '<arrow-style>hollow</arrow-style></arrow>':
            SmuflGlyphs.arrowWhiteUpLeft,
        '<tap hand="left"/>': SmuflGlyphs.guitarLeftHandTapping,
        '<brass-bend/>': SmuflGlyphs.brassBend,
        '<flip/>': SmuflGlyphs.brassFlip,
        '<smear/>': SmuflGlyphs.brassSmear,
        '<other-technical smufl="guitarShake"/>': SmuflGlyphs.guitarShake,
      };
      for (final MapEntry(key: technical, value: glyph) in signs.entries) {
        final staff = staffWith(technical);
        final head = glyphsOf(staff, ElementRole.notehead).single;
        final drawn = glyphsOf(staff, ElementRole.technique);
        expect(drawn.map((sign) => sign.glyph), [glyph], reason: technical);
        // Over its note, and clear of it.
        final sign = drawn.single.bounds;
        expect(
          sign.center.dx,
          closeTo(head.bounds.center.dx, 0.5),
          reason: technical,
        );
        expect(sign.bottom, lessThan(head.bounds.top), reason: technical);
        expect(wordsOf(staff), isEmpty, reason: technical);
      }
    });

    test('is written in the words the file gives, or those it is known by', () {
      const words = {
        '<tap>+</tap>': ['+'],
        '<tap/>': ['T'],
        '<other-technical>sul pont.</other-technical>': ['sul pont.'],
        // A bend is counted in whole tones.
        '<bend><bend-alter>2</bend-alter></bend>': ['full'],
        '<bend><bend-alter>1</bend-alter></bend>': ['½'],
        '<bend><bend-alter>3</bend-alter></bend>': ['1½'],
        '<bend><bend-alter>4</bend-alter></bend>': ['2'],
        '<bend><bend-alter>2</bend-alter><pre-bend/></bend>': ['pre full'],
        '<bend><bend-alter>2</bend-alter></bend>'
            '<bend><bend-alter>-2</bend-alter><release/></bend>': [
          'full',
          'release',
        ],
      };
      for (final MapEntry(key: technical, value: expected) in words.entries) {
        final staff = staffWith(technical);
        expect(wordsOf(staff), expected, reason: technical);
        expect(
          glyphsOf(staff, ElementRole.technique),
          isEmpty,
          reason: technical,
        );
      }
    });

    test('has a bend made with the bar drawn with the sign of it', () {
      final staff = staffWith(
        '<bend><bend-alter>-1</bend-alter><with-bar>dip</with-bar></bend>',
      );
      expect(
        glyphsOf(staff, ElementRole.technique).map((sign) => sign.glyph),
        [SmuflGlyphs.guitarVibratoBarDip],
      );
      expect(wordsOf(staff), ['½']);
    });

    test('is not drawn for an arrow the font has no sign for', () {
      // One that points both ways: the font has the eight that point one.
      final staff = staffWith(
        '<arrow><arrow-direction>left right</arrow-direction></arrow>',
      );
      expect(glyphsOf(staff, ElementRole.technique), isEmpty);
      expect(wordsOf(staff), isEmpty);
    });
  });

  group('a hammer-on and a pull-off', () {
    /// Two quarters, the first a third under the second for a hammer-on and
    /// the other way about for a pull-off, joined by [element].
    StaffLayout staffJoinedBy(String element, {String letter = ''}) {
      final pitches = element == 'hammer-on' ? ['E5', 'G5'] : ['G5', 'E5'];
      return staffOf('''
<measure number="1">${attributesXml()}
  ${noteXml(pitches.first, notations: '<technical><$element type="start" number="1">$letter</$element></technical>')}
  ${noteXml(pitches.last, notations: '<technical><$element type="stop" number="1"/></technical>')}
  ${noteXml('E5', type: 'half', duration: 8)}
</measure>
''');
    }

    for (final (element, letter) in const [
      ('hammer-on', 'H'),
      ('pull-off', 'P'),
    ]) {
      test('a $element is a curve from the one note to the other '
          'with its letter over it', () {
        // It was read as a name on each of the two notes, and not drawn.
        final staff = staffJoinedBy(element);
        final heads = glyphsOf(staff, ElementRole.notehead);
        final curve = staff.elements.whereType<CurveElement>().single;
        expect(curve.role, ElementRole.technique);
        expect(curve.start.dx, closeTo(heads[0].bounds.right, 0.5));
        expect(curve.end.dx, closeTo(heads[1].bounds.left, 0.5));
        // Over the heads: the stems of notes this high go down.
        expect(curve.start.dy, lessThan(heads[0].bounds.top));
        expect(curve.end.dy, lessThan(heads[1].bounds.top));

        final written = staff.elements.whereType<TextElement>().singleWhere(
          (text) => text.role == ElementRole.technique,
        );
        expect(written.text, letter);
        expect(
          written.bounds.center.dx,
          inExclusiveRange(heads[0].bounds.right, heads[1].bounds.left),
        );
        expect(written.bounds.bottom, lessThanOrEqualTo(curve.bounds.top));
      });
    }

    test('are given the letter the file writes for them', () {
      final staff = staffJoinedBy('hammer-on', letter: 'h.o.');
      expect(
        staff.elements
            .whereType<TextElement>()
            .where((text) => text.role == ElementRole.technique)
            .map((text) => text.text),
        ['h.o.'],
      );
    });

    /// Whether [curve] runs through the box of [written].
    bool crosses(CurveElement curve, TextElement written) {
      for (var i = 0; i <= 80; i++) {
        if (written.bounds.contains(curve.pointAt(i / 80))) return true;
      }
      return false;
    }

    test('written under a slur has that slur for its curve', () {
      // Guitar music is written so: the slur, and the name of what the left
      // hand does. Both were drawn, two curves from the one note to the
      // other, and the slur went through the letter.
      final staff = staffOf('''
<measure number="1">${attributesXml()}
  ${noteXml('E5', notations: '<slur type="start" number="1"/><technical><hammer-on type="start" number="1">H</hammer-on></technical>')}
  ${noteXml('G5', notations: '<slur type="stop" number="1"/><technical><hammer-on type="stop" number="1"/></technical>')}
  ${noteXml('E5', type: 'half', duration: 8)}
</measure>
''');
      final curve = staff.elements.whereType<CurveElement>().single;
      expect(curve.role, ElementRole.slur);
      final written = staff.elements.whereType<TextElement>().singleWhere(
        (text) => text.role == ElementRole.technique,
      );
      expect(written.text, 'H');
      expect(crosses(curve, written), isFalse);
      // On the far side of the slur from the notes, which it is bowed over.
      expect(written.bounds.bottom, lessThan(curve.pointAt(0.5).dy));
    });

    test('share the slur that is written over more notes than their two', () {
      // Two pull-offs in a row under one slur, as a tablature tutorial
      // writes them: three curves were drawn over three notes.
      final staff = staffOf('''
<measure number="1">${attributesXml()}
  ${noteXml('G5', notations: '<slur type="start" number="1"/><technical><pull-off type="start" number="1">P</pull-off></technical>')}
  ${noteXml('F5', notations: '<technical><pull-off type="stop" number="1"/><pull-off type="start" number="1">P</pull-off></technical>')}
  ${noteXml('E5', notations: '<slur type="stop" number="1"/><technical><pull-off type="stop" number="1"/></technical>')}
  ${noteXml('E5')}
</measure>
''');
      final curve = staff.elements.whereType<CurveElement>().single;
      expect(curve.role, ElementRole.slur);
      final written = staff.elements
          .whereType<TextElement>()
          .where((text) => text.role == ElementRole.technique)
          .toList();
      expect(written.map((text) => text.text), ['P', 'P']);
      for (final letter in written) {
        expect(crosses(curve, letter), isFalse);
      }
    });
  });

  group('a tremolo', () {
    /// A staff whose first note is [pitch] with a tremolo of [strokes], and
    /// [more] among its notations.
    StaffLayout staffWith({
      required String type,
      required int strokes,
      String pitch = 'E5',
      String more = '',
    }) => staffOf('''
<measure number="1">${attributesXml()}
  ${noteXml(pitch, type: type, duration: type == 'whole' ? 16 : 4, notations: '<ornaments><tremolo type="single">$strokes</tremolo></ornaments>$more')}
  ${type == 'whole' ? '' : noteXml('E5', type: 'half', duration: 8, dots: 1)}
</measure>
''');

    test('is drawn through the stem of its note, '
        'with as many strokes as it has', () {
      // Whatever it had, it was drawn as three strokes over the staff,
      // where a trill goes.
      const glyphs = {
        1: SmuflGlyphs.tremolo1,
        2: SmuflGlyphs.tremolo2,
        3: SmuflGlyphs.tremolo3,
      };
      for (final MapEntry(key: strokes, value: glyph) in glyphs.entries) {
        final staff = staffWith(type: 'quarter', strokes: strokes);
        final drawn = glyphsOf(staff, ElementRole.ornament).single;
        expect(drawn.glyph, glyph);

        final stem = staff.elements.whereType<LineElement>().firstWhere(
          (line) => line.role == ElementRole.stem,
        );
        expect(drawn.bounds.center.dx, closeTo(stem.from.dx, 0.1));
        final ends = [stem.from.dy, stem.to.dy]..sort();
        expect(drawn.bounds.top, greaterThan(ends.first));
        expect(drawn.bounds.bottom, lessThan(ends.last));
        // Clear of the notehead the stem hangs from.
        final head = glyphsOf(staff, ElementRole.notehead).first;
        expect(drawn.bounds.overlaps(head.bounds), isFalse);
      }
    });

    test('is drawn where the stem of a note without one would be', () {
      // Over a low note and under a high one. It was over the note whichever
      // way a stem would go, which is where the marks of a high note are.
      final low = staffWith(type: 'whole', strokes: 3, pitch: 'E4');
      final lowHead = glyphsOf(low, ElementRole.notehead).single;
      final overIt = glyphsOf(low, ElementRole.ornament).single;
      expect(overIt.glyph, SmuflGlyphs.tremolo3);
      expect(overIt.bounds.center.dx, closeTo(lowHead.bounds.center.dx, 0.1));
      expect(overIt.bounds.bottom, lessThan(lowHead.bounds.top));

      final high = staffWith(type: 'whole', strokes: 3);
      final highHead = glyphsOf(high, ElementRole.notehead).single;
      final underIt = glyphsOf(high, ElementRole.ornament).single;
      expect(underIt.bounds.center.dx, closeTo(highHead.bounds.center.dx, 0.1));
      expect(underIt.bounds.top, greaterThan(highHead.bounds.bottom));
    });

    test('of a note without a stem is clear of the accent of that note', () {
      // The accent is written on the side a stem would leave free, and the
      // strokes were on that side too, through it.
      for (final pitch in const ['E4', 'C5', 'A5']) {
        final staff = staffWith(
          type: 'whole',
          strokes: 3,
          pitch: pitch,
          more: '<articulations><accent/></articulations>',
        );
        final strokes = glyphsOf(staff, ElementRole.ornament).single;
        final accent = glyphsOf(staff, ElementRole.articulation).single;
        expect(
          strokes.bounds.overlaps(accent.bounds),
          isFalse,
          reason: 'on $pitch',
        );
      }
    });

    test('of the lower of two voices is drawn under its note', () {
      // Over it is where the upper voice has its notes.
      final staff = staffOf('''
<measure number="1">${attributesXml()}
  ${noteXml('G5', type: 'whole', duration: 16)}
  <backup><duration>16</duration></backup>
  ${noteXml('C5', type: 'whole', duration: 16, voice: 2, notations: '<ornaments><tremolo type="single">3</tremolo></ornaments>')}
</measure>
''');
      final strokes = glyphsOf(staff, ElementRole.ornament).single;
      for (final head in glyphsOf(staff, ElementRole.notehead)) {
        expect(strokes.bounds.overlaps(head.bounds), isFalse);
      }
      final lower = glyphsOf(
        staff,
        ElementRole.notehead,
      ).reduce((a, b) => a.bounds.top > b.bounds.top ? a : b);
      expect(strokes.bounds.top, greaterThan(lower.bounds.bottom));
    });

    test('that is not measured is a buzz roll', () {
      // A roll of no counted strokes, which a file writes as a tremolo of
      // none. It was drawn as one stroke: eighths, to the player.
      final staff = staffOf('''
<measure number="1">${attributesXml()}
  ${noteXml('E5', notations: '<ornaments><tremolo type="unmeasured">0</tremolo></ornaments>')}
  ${noteXml('E5', type: 'half', duration: 8, dots: 1)}
</measure>
''');
      expect(
        glyphsOf(staff, ElementRole.ornament).single.glyph,
        SmuflGlyphs.buzzRoll,
      );
    });

    test('of three strokes stays off the head of a note with a flag', () {
      // A flag has the far end of the stem, and the strokes were moved
      // towards the note for it by a share of the stem, which for three of
      // them was onto the notehead.
      final staff = staffOf('''
<measure number="1">${attributesXml()}
  ${noteXml('E5', type: 'eighth', duration: 2, notations: '<ornaments><tremolo type="single">3</tremolo></ornaments>')}
  ${noteXml('E5', type: 'eighth', duration: 2)}
  ${noteXml('E5', type: 'half', duration: 8, dots: 1)}
</measure>
''');
      final strokes = glyphsOf(staff, ElementRole.ornament).single;
      final head = glyphsOf(staff, ElementRole.notehead).first;
      expect(strokes.bounds.overlaps(head.bounds), isFalse);
    });
  });
}
