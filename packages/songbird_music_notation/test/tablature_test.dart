import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songbird_music_notation/songbird_music_notation.dart';
import 'package:songbird_score/songbird_score.dart';
import 'package:songbird_smufl/songbird_smufl.dart';

import 'support/snippet.dart';

/// A guitar's tablature staff.
///
/// Tablature says which string to stop and where, not which note to play, so
/// none of the ordinary machinery applies to it: no noteheads, no ledger
/// lines, no stems.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SmuflFont font;

  setUpAll(() async {
    final bytes = await rootBundle.load(
      'packages/songbird_smufl/assets/fonts/Bravura.otf',
    );
    await (FontLoader(
      'packages/songbird_smufl/Bravura',
    )..addFont(Future.value(bytes))).load();
    font = await loadBravura();
  });

  Score buildTabScore() {
    final guitar = Part(id: 'P1', name: 'Guitar');
    final measure = Measure(number: '1');
    measure.attributes
      ..time = TimeSignature.simple(4, 4)
      ..clefs[1] = const Clef(sign: ClefSign.tab, line: 5)
      ..staffDetails[allStaves] = const StaffDetails(staffLines: 6);

    // An open top string, then a chord across the two lowest.
    measure.add(
      Chord(
        position: Fraction.zero,
        rhythm: const RhythmicDuration(NoteType.quarter),
        notes: [Note(pitch: Pitch.parse('E5'), string: 1, fret: 0)],
      ),
    );
    measure.add(
      Chord(
        position: Fraction(1, 4),
        rhythm: const RhythmicDuration(NoteType.quarter),
        notes: [
          Note(pitch: Pitch.parse('E2'), string: 6, fret: 0),
          Note(pitch: Pitch.parse('C3'), string: 5, fret: 3),
        ],
      ),
    );
    guitar.measures.add(measure);
    return Score(parts: [guitar]);
  }

  test('a note is written as its fret number on its string', () {
    final layout = LayoutEngine(font: font).layout(buildTabScore(), width: 120);
    final staff = layout.systems.single.staves.single;
    expect(staff.geometry.lineCount, 6);

    final numbers = staff.elements
        .whereType<TextElement>()
        .where((element) => element.role == ElementRole.tabNumber)
        .toList();
    expect(numbers.map((element) => element.text), ['0', '0', '3']);

    // The top string is written on the top line, the sixth on the bottom.
    final top = numbers.first;
    expect(top.origin.dy, closeTo(staff.geometry.lineY(6), 0.6));
    final sixth = numbers[1];
    expect(sixth.origin.dy, closeTo(staff.geometry.lineY(1), 0.6));
    final fifth = numbers[2];
    expect(fifth.origin.dy, closeTo(staff.geometry.lineY(2), 0.6));

    // And is a number, not a note: nothing is drawn that belongs to one.
    for (final role in const [
      ElementRole.notehead,
      ElementRole.stem,
      ElementRole.flag,
      ElementRole.ledgerLine,
      ElementRole.accidental,
    ]) {
      expect(
        staff.elements.where((element) => element.role == role),
        isEmpty,
        reason: 'a tablature staff drew a ${role.name}',
      );
    }
  });

  test('the tablature sign is centred on the staff it labels', () {
    // It names no line — it is a label for the whole staff — so a `<line>` in
    // the file must not push it up or down.
    final layout = LayoutEngine(font: font).layout(buildTabScore(), width: 120);
    final staff = layout.systems.single.staves.single;
    final clef = staff.elements.firstWhere(
      (element) => element.role == ElementRole.clef,
    );
    final geometry = staff.geometry;
    expect(
      clef.bounds.center.dy,
      closeTo((geometry.lineY(1) + geometry.lineY(6)) / 2, 0.1),
    );
  });

  test('a slur of the upper of two voices is bowed away from the staff', () {
    // Fret numbers have no stems to say which voice is the upper one, and the
    // slur was bowed down across the numbers of the strings below.
    CurveElement slurWith({required bool secondVoice}) {
      Chord fret(int beat, int string, int fret, {int voice = 1}) => Chord(
        position: Fraction(beat, 4),
        rhythm: const RhythmicDuration(NoteType.half),
        voice: voice,
        stem: voice == 1 ? StemDirection.up : StemDirection.down,
        notes: [Note(pitch: Pitch.parse('E4'), string: string, fret: fret)],
      );
      final guitar = Part(id: 'P1', name: 'Guitar');
      final measure = Measure(number: '1');
      measure.attributes
        ..time = TimeSignature.simple(4, 4)
        ..clefs[1] = const Clef(sign: ClefSign.tab, line: 5)
        ..staffDetails[allStaves] = const StaffDetails(staffLines: 6);
      final from = fret(0, 1, 5);
      final to = fret(2, 1, 7);
      measure
        ..add(from)
        ..add(to);
      if (secondVoice) {
        measure.add(
          Chord(
            position: Fraction.zero,
            rhythm: const RhythmicDuration(NoteType.whole),
            voice: 2,
            stem: StemDirection.down,
            notes: [Note(pitch: Pitch.parse('E2'), string: 6, fret: 0)],
          ),
        );
      }
      guitar.measures.add(measure);
      guitar.spanners.add(Slur(start: from, end: to));
      final staff = LayoutEngine(
        font: font,
      ).layout(Score(parts: [guitar]), width: 80).systems.single.staves.single;
      return staff.elements.whereType<CurveElement>().single;
    }

    final alone = slurWith(secondVoice: false);
    final upper = slurWith(secondVoice: true);
    // Up is towards smaller y: the curve rises from where it starts.
    expect(alone.control1.dy, lessThan(alone.start.dy));
    expect(upper.control1.dy, lessThan(upper.start.dy));
    expect(upper.start.dy, closeTo(alone.start.dy, 0.01));
  });

  test('a click on a fret number finds the note it stands for', () {
    // A number is written on the line of its string, and the click went to
    // the line.
    final layout = LayoutEngine(font: font).layout(buildTabScore(), width: 120);
    final system = layout.systems.single;
    final staff = system.staves.single;
    final numbers = staff.elements.whereType<TextElement>().where(
      (element) => element.role == ElementRole.tabNumber,
    );
    expect(numbers, hasLength(3));
    for (final number in numbers) {
      final centre = number.bounds.center;
      final hit = layout.hitTest(
        Offset(system.left + centre.dx, staff.pageY(centre.dy)),
      );
      expect(hit!.element.role, ElementRole.tabNumber);
      expect(hit.event, same(number.owner));
    }
  });

  test('a tap and a bend are written over the figures they are said of', () {
    // A tablature says the string and the finger by where a figure stands,
    // and nothing was written over it at all: nor what it does not say.
    final score = buildTabScore();
    final chords = score.parts.single.measures.single.events
        .whereType<Chord>()
        .toList();
    chords.first.notes.single.tap = const Tap();
    chords.last.notes.last.bends = const [Bend(semitones: 2)];

    final staff = LayoutEngine(
      font: font,
    ).layout(score, width: 120).systems.single.staves.single;
    final written = staff.elements
        .whereType<TextElement>()
        .where((text) => text.role == ElementRole.technique)
        .toList();
    expect(written.map((text) => text.text), ['T', 'full']);
    for (final text in written) {
      expect(text.bounds.bottom, lessThan(0), reason: '${text.text} is on it');
    }
    // And not the string of the note, which its figure stands on.
    expect(
      staff.elements.whereType<GlyphElement>().where(
        (glyph) => glyph.role == ElementRole.technique,
      ),
      isEmpty,
    );
  });

  test('the number of a triplet is written clear of the strings', () {
    // Among the string lines a figure is a fret to play. The 3 was set just
    // past the figures of its own notes, which for notes on the lower
    // strings is in the middle of the staff.
    for (final string in const [1, 3, 6]) {
      String eighthOfTheTriplet(String tuplet) =>
          '<note><pitch><step>E</step><octave>3</octave></pitch>'
          '<duration>4</duration><voice>1</voice><type>eighth</type>'
          '<time-modification><actual-notes>3</actual-notes>'
          '<normal-notes>2</normal-notes></time-modification>'
          '<stem>none</stem><notations>$tuplet'
          '<technical><string>$string</string><fret>2</fret></technical>'
          '</notations></note>';
      final staff = LayoutEngine(font: font)
          .layout(
            scoreOfMeasures('''
<measure number="1">
  <attributes><divisions>12</divisions>
    <time><beats>1</beats><beat-type>4</beat-type></time>
    <clef><sign>TAB</sign><line>5</line></clef>
    <staff-details><staff-lines>6</staff-lines></staff-details></attributes>
  ${eighthOfTheTriplet('<tuplet type="start" bracket="no"/>')}
  ${eighthOfTheTriplet('')}
  ${eighthOfTheTriplet('<tuplet type="stop"/>')}
</measure>'''),
            width: 40,
          )
          .systems
          .single
          .staves
          .single;
      final number = staff.elements.whereType<TextElement>().singleWhere(
        (text) => text.role == ElementRole.tuplet,
      );
      expect(
        number.bounds.bottom <= 0 || number.bounds.top >= staff.geometry.height,
        isTrue,
        reason: 'on string $string it is at ${number.bounds}',
      );
    }
  });

  test('a slur over the strings between its notes '
      'is clear of the figures on them', () {
    // A slur keeps off the notes it passes, and a figure was not counted as
    // one: an arpeggio up the strings and down again had its slur through
    // the figures on the string in the middle.
    final guitar = Part(id: 'P1', name: 'Guitar');
    final measure = Measure(number: '1');
    measure.attributes
      ..time = TimeSignature.simple(4, 4)
      ..clefs[1] = const Clef(sign: ClefSign.tab, line: 5)
      ..staffDetails[allStaves] = const StaffDetails(staffLines: 6);
    for (final (i, string) in const [5, 3, 2, 1, 2, 3, 4, 5].indexed) {
      measure.add(
        Chord(
          position: Fraction(i, 8),
          rhythm: const RhythmicDuration(NoteType.eighth),
          notes: [Note(pitch: Pitch.parse('E4'), string: string, fret: 0)],
        ),
      );
    }
    guitar.measures.add(measure);
    guitar.spanners.add(
      Slur(start: measure.events.first, end: measure.events.last),
    );
    final staff = LayoutEngine(
      font: font,
    ).layout(Score(parts: [guitar]), width: 80).systems.single.staves.single;
    final slur = staff.elements.whereType<CurveElement>().single;
    final figures = staff.elements.where(
      (element) => element.role == ElementRole.tabNumber,
    );
    expect(figures, hasLength(8));
    for (var i = 0; i <= 80; i++) {
      final point = slur.pointAt(i / 80);
      for (final figure in figures) {
        expect(
          figure.bounds.contains(point),
          isFalse,
          reason: 'the slur runs through the figure at ${figure.bounds}',
        );
      }
    }
  });

  test('a dotted chord is given the same room whatever notes it has', () {
    // Two notes a second apart are written on either side of their stem,
    // and the dots go past the one set aside: room that was kept on a
    // tablature too, where the figures stand over each other on their
    // strings and nothing is set aside.
    double widthOfMeasureWith(String upperPitch) {
      final guitar = Part(id: 'P1', name: 'Guitar');
      final measure = Measure(number: '1');
      measure.attributes
        ..time = TimeSignature.simple(3, 4)
        ..clefs[1] = const Clef(sign: ClefSign.tab, line: 5)
        ..staffDetails[allStaves] = const StaffDetails(staffLines: 6);
      for (var beat = 0; beat < 2; beat++) {
        measure.add(
          Chord(
            position: Fraction(beat * 3, 8),
            rhythm: const RhythmicDuration(NoteType.quarter, dots: 1),
            notes: [
              Note(pitch: Pitch.parse('E4'), string: 2, fret: 5),
              Note(pitch: Pitch.parse(upperPitch), string: 1, fret: 1),
            ],
          ),
        );
      }
      guitar.measures.add(measure);
      final slot =
          LayoutEngine(
                font: font,
              )
              .layout(Score(parts: [guitar]), width: 200)
              .systems
              .single
              .measures
              .single;
      return slot.right - slot.left;
    }

    expect(widthOfMeasureWith('F4'), closeTo(widthOfMeasureWith('G4'), 0.01));
  });
}
