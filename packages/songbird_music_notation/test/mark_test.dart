import 'dart:math' as math;
import 'dart:ui' show Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:songbird_music_notation/songbird_music_notation.dart';
import 'package:songbird_score/songbird_score.dart';

import 'support/showcase.dart';
import 'support/snippet.dart';

/// The marks that are not notes, and the heights they find.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadShowcase);

  test('marks that do not collide share a line', () {
    // Each direction used to be stacked outwards from the last, so a page of
    // dynamics walked steadily down the score: the p in the first measure and
    // the ff in the third ended up at two different heights for no reason a
    // reader could see.
    final staff = wide.systems.single.staves.firstWhere(
      (staff) => staff.part.name == 'Voice',
    );
    final dynamics = staff.elements
        .whereType<GlyphElement>()
        .where((element) => element.role == ElementRole.dynamics)
        .toList();
    expect(dynamics, hasLength(greaterThan(1)));
    // Their feet, not their boxes: a p and an ff stand on the same line and
    // are not the same height.
    expect(
      dynamics
          .map(
            (e) =>
                (e.origin.dy - metrics.glyphBottom(e.glyph)).toStringAsFixed(2),
          )
          .toSet(),
      hasLength(1),
    );
  });

  test('several marks in one direction are printed in a row', () {
    // A segno and a coda given together used to be drawn one on top of the
    // other, because each took the direction's x rather than following on.
    final glyphs = <GlyphElement>[];
    for (final staff in showcaseStaves()) {
      for (final element in staff.elements) {
        if (element is! GlyphElement) continue;
        if (element.glyph == NotationGlyphs.segno ||
            element.glyph == NotationGlyphs.coda) {
          glyphs.add(element);
        }
      }
    }
    expect(glyphs, hasLength(2));
    final xs = glyphs.map((g) => g.origin.dx).toList()..sort();
    expect(xs.last - xs.first, greaterThan(1));
  });

  test('a tempo mark draws its beat from the music font', () {
    // Written as the character U+2669 it comes out at the size of a letter,
    // and on most machines it does not come out at all.
    final staff = wide.systems.single.staves.first;
    final beats = staff.elements.whereType<GlyphElement>().where(
      (element) =>
          element.glyph == NotationGlyphs.metronomeNote(NoteType.quarter),
    );
    // One for the tempo the piece opens in, and one where the metre changes.
    expect(beats, hasLength(2));
    final text = staff.elements.whereType<TextElement>().map(
      (element) => element.text,
    );
    expect(text, isNot(contains(contains('\u2669'))));
    expect(text, contains(' = 88'));
  });

  test('a tempo mark reads along its note', () {
    // The note is three times the height of the words. Lining their blocks up
    // leaves the "= 88" floating well above the notehead it belongs to.
    final staff = wide.systems.single.staves.first;
    final beat = staff.elements.whereType<GlyphElement>().firstWhere(
      (element) =>
          element.glyph == NotationGlyphs.metronomeNote(NoteType.quarter),
    );
    final text = staff.elements.whereType<TextElement>().firstWhere(
      (element) => element.text.trim() == '= 88',
    );
    // The foot of the note and the baseline of the words are one line.
    expect(
      text.origin.dy,
      closeTo(beat.origin.dy - metrics.glyphBottom(beat.glyph) * 0.75, 0.01),
      reason: 'the words stand on the foot of the note, not above it',
    );
  });

  test('the dot of a dotted beat stands beside its notehead', () {
    // "Dotted quarter = 58". The dot says the beat is half as long again, and
    // it says so from beside the head of the note, as a dot does in the
    // staff. Lifted to the middle of the stem it reads as a speck on the page.
    final staff = wide.systems.single.staves.first;
    final dot = staff.elements.whereType<GlyphElement>().singleWhere(
      (element) => element.glyph == NotationGlyphs.metronomeDot,
    );
    final beat = staff.elements.whereType<GlyphElement>().singleWhere(
      (element) =>
          element.glyph == NotationGlyphs.metronomeNote(NoteType.quarter) &&
          identical(element.owner, dot.owner),
    );
    final words = staff.elements.whereType<TextElement>().singleWhere(
      (element) => identical(element.owner, dot.owner),
    );
    expect(words.text, ' = 58');

    // The head of the note is drawn on the glyph's own origin.
    expect(dot.origin.dy, beat.origin.dy);
    expect(dot.scale, beat.scale);
    // After the note and before the words, and near enough to the note to
    // be read with it.
    final noteRight =
        beat.origin.dx + metrics.advanceWidth(beat.glyph) * beat.scale;
    expect(dot.origin.dx, greaterThan(noteRight));
    expect(dot.origin.dx, lessThan(noteRight + 0.5));
    expect(
      dot.origin.dx + metrics.advanceWidth(dot.glyph) * dot.scale,
      lessThanOrEqualTo(words.bounds.left),
    );
  });

  test('a beat that is not dotted has no dot', () {
    final staff = wide.systems.single.staves.first;
    final words = staff.elements.whereType<TextElement>().singleWhere(
      (element) => element.text == ' = 88',
    );
    expect(
      staff.elements.whereType<GlyphElement>().where(
        (element) =>
            element.glyph == NotationGlyphs.metronomeDot &&
            identical(element.owner, words.owner),
      ),
      isEmpty,
    );
  });

  group('a tempo mark', () {
    /// What is drawn of the tempo mark [metronome] is written as, from left
    /// to right: the text of its words and the name of each glyph.
    List<String> drawnOf(String metronome) {
      final staff = LayoutEngine(font: font)
          .layout(
            scoreOfMeasures('''
<measure number="1">${attributesXml()}
  <direction placement="above"><direction-type>$metronome</direction-type></direction>
  ${noteXml('C5', type: 'whole', duration: 16)}
</measure>
'''),
            width: 80,
          )
          .systems
          .single
          .staves
          .single;
      final mark = staff.elements
          .where((element) => element.owner is Direction)
          .toList();
      mark.sort((a, b) => a.bounds.left.compareTo(b.bounds.left));
      return [
        for (final element in mark)
          switch (element) {
            TextElement(:final text) => text,
            GlyphElement(:final glyph) => glyph.name,
            _ => '?',
          },
      ];
    }

    test('is written between the parentheses the file asks for', () {
      // Most files that give a tempo in words give the number after it in
      // parentheses, and they were left out.
      expect(
        drawnOf('''
<metronome parentheses="yes">
  <beat-unit>quarter</beat-unit><per-minute>120</per-minute>
</metronome>'''),
        [
          '(',
          NotationGlyphs.metronomeNote(NoteType.quarter).name,
          ' = 120',
          ')',
        ],
      );
    });

    test('gives a tempo that is no plain number as the file has it', () {
      // "About 120", or a range. It was read as no tempo at all, and the
      // note was drawn with nothing after it.
      expect(
        drawnOf('''
<metronome>
  <beat-unit>quarter</beat-unit><per-minute>c. 120</per-minute>
</metronome>'''),
        [NotationGlyphs.metronomeNote(NoteType.quarter).name, ' = c. 120'],
      );
    });

    test('that sets one note equal to another draws them both', () {
      // "Dotted quarter = half", where the beat changes and the pulse does
      // not. Only the first note was drawn, with nothing after it.
      expect(
        drawnOf('''
<metronome>
  <beat-unit>quarter</beat-unit><beat-unit-dot/>
  <beat-unit>half</beat-unit>
</metronome>'''),
        [
          NotationGlyphs.metronomeNote(NoteType.quarter).name,
          NotationGlyphs.metronomeDot.name,
          ' = ',
          NotationGlyphs.metronomeNote(NoteType.half).name,
        ],
      );
    });
  });

  test('a dynamic the font has no sign for is written in words', () {
    // A file gives a dynamic outside the list of the format as text, and
    // nothing was drawn of it.
    final staff = LayoutEngine(font: font)
        .layout(
          scoreOfMeasures('''
<measure number="1">${attributesXml()}
  <direction placement="below"><direction-type>
    <dynamics><other-dynamics>sfzp</other-dynamics></dynamics>
  </direction-type></direction>
  ${noteXml('C5', type: 'whole', duration: 16)}
</measure>
'''),
          width: 80,
        )
        .systems
        .single
        .staves
        .single;
    final written = staff.elements.whereType<TextElement>().singleWhere(
      (element) => element.text == 'sfzp',
    );
    expect(written.role, ElementRole.dynamics);
    expect(written.italic, isTrue);
    expect(written.bounds.top, greaterThan(staff.geometry.height));
    final head = staff.elements.whereType<GlyphElement>().singleWhere(
      (element) => element.role == ElementRole.notehead,
    );
    expect(written.bounds.left, closeTo(head.origin.dx, 0.01));
  });

  group('words at the end of a system', () {
    /// Four quarters with [text] written over the last of them.
    Score scoreEndingIn(String text, {Placement? placement}) {
      final part = Part(id: 'P1', name: 'Voice');
      final measure = Measure(number: '1');
      measure.attributes
        ..time = TimeSignature.simple(4, 4)
        ..clefs[1] = Clef.treble;
      for (var i = 0; i < 4; i++) {
        measure.add(
          Chord(
            position: Fraction(i, 4),
            rhythm: const RhythmicDuration(NoteType.quarter),
            notes: [Note(pitch: Pitch.parse('C5'))],
          ),
        );
      }
      measure.add(
        Direction(
          position: Fraction(3, 4),
          placement: placement,
          types: [WordsDirection(text)],
        ),
      );
      part.measures.add(measure);
      return Score(parts: [part]);
    }

    TextElement wordsOf(ScoreLayout built, String text) => built
        .systems
        .single
        .staves
        .single
        .elements
        .whereType<TextElement>()
        .singleWhere((element) => element.text == text);

    test('end at the margin, not past it', () {
      // "D.S. al Coda" is written at the last beat of the last measure, and
      // set from there it runs off the paper.
      const text = 'D.S. al Coda';
      for (final placement in [Placement.above, Placement.below]) {
        final built = LayoutEngine(
          font: font,
        ).layout(scoreEndingIn(text, placement: placement), width: 52);
        final system = built.systems.single;
        // The system is set to the full measure, so the staff ends on the
        // margin.
        expect(
          system.left + system.width,
          closeTo(built.size.width - const EngravingStyle().pageMargin, 0.001),
        );
        final words = wordsOf(built, text);
        final beat = system.measures.single.xFor(Fraction(3, 4));
        expect(words.bounds.right, lessThanOrEqualTo(system.width));
        expect(words.bounds.right, greaterThan(system.width - 1));
        // Moved back, that is: it would have begun at its note.
        expect(words.bounds.left, lessThan(beat));
      }
    });

    test('begin at their note when the line has room for them', () {
      // A last system that stops short of the margin leaves white after it,
      // and words may run into that: nothing cuts them off there.
      const text = 'D.S. al Coda';
      final built = LayoutEngine(
        font: font,
      ).layout(scoreEndingIn(text), width: 80);
      final system = built.systems.single;
      final words = wordsOf(built, text);
      expect(
        words.bounds.left,
        closeTo(system.measures.single.xFor(Fraction(3, 4)), 0.01),
      );
      expect(words.bounds.right, greaterThan(system.width));
      expect(
        system.left + words.bounds.right,
        lessThan(built.size.width - const EngravingStyle().pageMargin),
      );
    });

    test('stay at their note in a measure longer than the page', () {
      // A measure is never broken, so on a page too narrow for it the staff
      // runs on past the margin. Held to the margin all the same, the words
      // over a note out there were brought back to the head of the measure.
      final part = Part(id: 'P1', name: 'Voice');
      final measure = Measure(number: '1');
      measure.attributes
        ..time = TimeSignature.simple(4, 4)
        ..clefs[1] = Clef.treble;
      for (var i = 0; i < 16; i++) {
        measure.add(
          Chord(
            position: Fraction(i, 16),
            rhythm: const RhythmicDuration(NoteType.sixteenth),
            notes: [Note(pitch: Pitch.parse('C5'))],
          ),
        );
      }
      const text = 'dolce';
      measure.add(
        Direction(
          position: Fraction(11, 16),
          placement: Placement.below,
          types: const [WordsDirection(text)],
        ),
      );
      part.measures.add(measure);

      final built = LayoutEngine(
        font: font,
      ).layout(Score(parts: [part]), width: 30);
      final system = built.systems.single;
      final margin = built.size.width - const EngravingStyle().pageMargin;
      final note = system.measures.single.xFor(Fraction(11, 16));
      expect(system.left + system.width, greaterThan(margin));
      expect(system.left + note, greaterThan(margin));
      final words = wordsOf(built, text);
      expect(words.bounds.left, closeTo(note, 0.01));
      expect(words.bounds.right, lessThanOrEqualTo(system.width));
    });

    test('are never moved off the left of the page to fit', () {
      const text = 'Da Capo al Segno, e poi la Coda senza replica';
      final built = LayoutEngine(
        font: font,
      ).layout(scoreEndingIn(text), width: 40);
      expect(wordsOf(built, text).bounds.left, 0);
    });

    test('the showcase ends on one', () {
      for (final built in [layout, wide]) {
        final system = built.systems.last;
        final words = system.staves.first.elements
            .whereType<TextElement>()
            .singleWhere((element) => element.text == 'D.S. al Coda');
        expect(
          system.left + words.bounds.right,
          lessThanOrEqualTo(
            built.size.width - const EngravingStyle().pageMargin + 0.001,
          ),
        );
        expect(words.bounds.right, greaterThan(system.measures.last.musicLeft));
      }
      // On the narrow page the last system is set to the full measure, and
      // the words had to be moved back to end with it.
      final system = layout.systems.last;
      final words = system.staves.first.elements
          .whereType<TextElement>()
          .singleWhere((element) => element.text == 'D.S. al Coda');
      expect(words.bounds.right, lessThanOrEqualTo(system.width));
      expect(words.bounds.right, greaterThan(system.width - 1));
    });
  });

  test('a staccato dot sits under the middle of its notehead', () {
    // Placed by its origin the dot lands beside the note and inside the staff:
    // the glyph is neither centred on its origin nor started at it.
    final staff = wide.systems.single.staves.first;
    final dot = staff.elements.whereType<GlyphElement>().firstWhere(
      (element) => element.role == ElementRole.articulation,
    );
    final chord = dot.owner;
    final head = staff.elements.whereType<GlyphElement>().firstWhere(
      (element) =>
          element.role == ElementRole.notehead &&
          identical(element.owner, chord),
    );
    final drawnLeft = dot.origin.dx + metrics.glyphLeft(dot.glyph);
    expect(
      drawnLeft + dot.size.width / 2,
      closeTo(head.origin.dx + head.size.width / 2, 0.05),
    );
    // And clear of the staff rather than sitting on the bottom line.
    final top = dot.origin.dy - metrics.glyphTop(dot.glyph);
    expect(top, greaterThan(staff.geometry.lineY(1)));
  });

  test('a staccato is written against its note, not above the staff', () {
    // Set clear of the whole staff, the dot on a note in the middle of it
    // ended up four spaces above, with nothing in between to say what it
    // belonged to.
    final part = Part(id: 'P1', name: 'Flute');
    final measure = Measure(number: '1');
    measure.attributes
      ..time = TimeSignature.simple(4, 4)
      ..clefs[1] = Clef.treble;
    final chord = Chord(
      position: Fraction.zero,
      rhythm: const RhythmicDuration(NoteType.quarter),
      stem: StemDirection.up,
      notes: [Note(pitch: Pitch.parse('B4'))],
      articulations: const [Articulation.staccato],
    );
    measure.add(chord);
    part.measures.add(measure);

    final built = LayoutEngine(
      font: font,
    ).layout(Score(parts: [part]), width: 60);
    final staff = built.systems.single.staves.single;
    final head = staff.elements.firstWhere(
      (element) => element.role == ElementRole.notehead,
    );
    final dot = staff.elements.firstWhere(
      (element) => element.role == ElementRole.articulation,
    );

    // Below the note, since the stem is above it, and within a space of it.
    expect(dot.bounds.top, greaterThan(head.bounds.bottom));
    expect(dot.bounds.top - head.bounds.bottom, lessThan(1.2));
    expect(
      dot.bounds.bottom,
      lessThan(staff.geometry.lineY(1) + 0.01),
      reason: 'the dot was pushed outside the staff',
    );
  });

  group('a fermata', () {
    StaffLayout staffOf(String notes) => LayoutEngine(font: font)
        .layout(
          scoreOfMeasures(
            '<measure number="1">${attributesXml()}$notes</measure>',
          ),
          width: 60,
        )
        .systems
        .single
        .staves
        .single;

    Rect fermataOf(StaffLayout staff) => staff.elements
        .singleWhere((element) => element.role == ElementRole.fermata)
        .bounds;

    List<Rect> boxesOf(StaffLayout staff, ElementRole role) => [
      for (final element in staff.elements)
        if (element.role == role) element.bounds,
    ];

    const upright = '<fermata type="upright"/>';
    const inverted = '<fermata type="inverted"/>';

    test('is past the end of a stem that goes its way', () {
      // It was set a space and a half from the notehead whichever way the
      // stem went, and a stem is three and a half long: the upper voice of
      // a piano score, stemmed up, had its pauses drawn through its stems.
      final over = staffOf(
        noteXml(
              'E5',
              type: 'half',
              duration: 8,
              stem: 'up',
              notations: upright,
            ) +
            noteXml('C5', type: 'half', duration: 8),
      );
      final stemUp = boxesOf(over, ElementRole.stem).first;
      expect(fermataOf(over).bottom, lessThan(stemUp.top));

      final under = staffOf(
        noteXml(
              'G4',
              type: 'half',
              duration: 8,
              stem: 'down',
              notations: inverted,
            ) +
            noteXml('C5', type: 'half', duration: 8),
      );
      final stemDown = boxesOf(under, ElementRole.stem).first;
      expect(fermataOf(under).top, greaterThan(stemDown.bottom));
    });

    test('is past the beam and the flag of its note', () {
      final beamed = staffOf(
        noteXml(
              'E5',
              type: 'eighth',
              duration: 2,
              stem: 'up',
              beams: '<beam number="1">begin</beam>',
              notations: upright,
            ) +
            noteXml(
              'G5',
              type: 'eighth',
              duration: 2,
              stem: 'up',
              beams: '<beam number="1">end</beam>',
            ) +
            noteXml('C5', type: 'half', dots: 1, duration: 12),
      );
      for (final beam in boxesOf(beamed, ElementRole.beam)) {
        expect(fermataOf(beamed).overlaps(beam), isFalse);
      }

      final flagged = staffOf(
        noteXml(
              'E5',
              type: 'eighth',
              duration: 2,
              stem: 'up',
              notations: upright,
            ) +
            noteXml('C5', type: 'eighth', duration: 2) +
            noteXml('C5', type: 'half', dots: 1, duration: 12),
      );
      expect(
        fermataOf(flagged).overlaps(boxesOf(flagged, ElementRole.flag).first),
        isFalse,
      );
    });

    test('of the lower of two voices is past the notes of the upper one', () {
      // Written over the staff for a voice whose stems go down: the notes
      // and the stem of the other voice are between it and its own note.
      final upperVoice = noteXml('E5', type: 'half', duration: 8, stem: 'up');
      final lowerVoice = [
        noteXml(
          'G4',
          type: 'half',
          duration: 8,
          voice: 2,
          stem: 'down',
          notations: upright,
        ),
        noteXml('G4', type: 'half', duration: 8, voice: 2, stem: 'down'),
      ].join();
      final staff = staffOf(
        '$upperVoice$upperVoice'
        '<backup><duration>16</duration></backup>'
        '$lowerVoice',
      );
      final fermata = fermataOf(staff);
      for (final stem in boxesOf(staff, ElementRole.stem)) {
        expect(fermata.overlaps(stem), isFalse);
      }
      for (final head in boxesOf(staff, ElementRole.notehead)) {
        expect(fermata.overlaps(head), isFalse);
      }
    });

    test('is outside the accent of its note', () {
      final staff = staffOf(
        noteXml(
              'A5',
              type: 'half',
              duration: 8,
              notations: '<articulations><accent/></articulations>$upright',
            ) +
            noteXml('C5', type: 'half', duration: 8),
      );
      final accent = boxesOf(staff, ElementRole.articulation).single;
      expect(fermataOf(staff).bottom, lessThan(accent.top));
    });

    test('stays a space and a half over a note whose stem goes down', () {
      final staff = staffOf(
        noteXml('C5', type: 'half', duration: 8, notations: upright) +
            noteXml('C5', type: 'half', duration: 8),
      );
      // Over the staff, not over the note inside it.
      expect(fermataOf(staff).bottom, closeTo(-1.5, 0.01));
    });
  });

  test('a tuplet without a bracket keeps its number against the notes', () {
    // A bracket has to stand off by its own height so its hooks clear the
    // music; a number written on its own does not, and given that room it
    // floated away from the notes it counts.
    final part = Part(id: 'P1', name: 'Flute');
    final measure = Measure(number: '1');
    measure.attributes
      ..time = TimeSignature.simple(4, 4)
      ..clefs[1] = Clef.treble;
    final chords = [
      for (var i = 0; i < 3; i++)
        Chord(
          position: Fraction(i, 12),
          rhythm: const RhythmicDuration(NoteType.eighth),
          stem: StemDirection.down,
          notes: [Note(pitch: Pitch.parse('G5'))],
        ),
    ];
    for (final chord in chords) {
      measure.add(chord);
    }
    part.measures.add(measure);
    part.spanners.add(
      Tuplet(start: chords.first, end: chords.last, bracket: false),
    );

    final built = LayoutEngine(
      font: font,
    ).layout(Score(parts: [part]), width: 60);
    final staff = built.systems.single.staves.single;
    final number = staff.elements.firstWhere(
      (element) => element.role == ElementRole.tuplet,
    );
    final highest = staff.elements
        .where((element) => element.role == ElementRole.notehead)
        .map((element) => element.bounds.top)
        .reduce(math.min);
    expect(number.bounds.bottom, lessThan(highest));
    expect(highest - number.bounds.bottom, lessThan(1.0));
  });

  test('a tuplet that begins on a rest is bracketed from the rest', () {
    // A triplet of a rest and two notes, as a file writes it: the rest is
    // counted in the three like a note, and the bracket begins over it.
    String tripletEighthXml(String sounding, {String tuplet = ''}) =>
        '''
<note>$sounding<duration>4</duration><voice>1</voice><type>eighth</type>
  <time-modification><actual-notes>3</actual-notes>
    <normal-notes>2</normal-notes></time-modification>
  ${tuplet.isEmpty ? '' : '<notations><tuplet type="$tuplet"/></notations>'}
</note>''';
    const g = '<pitch><step>G</step><octave>4</octave></pitch>';
    final staff = LayoutEngine(font: font)
        .layout(
          scoreOfMeasures('''
<measure number="1">
  <attributes><divisions>12</divisions>
    <time><beats>2</beats><beat-type>4</beat-type></time>
    <clef><sign>G</sign><line>2</line></clef></attributes>
  ${tripletEighthXml('<rest/>', tuplet: 'start')}${tripletEighthXml(g)}
  ${tripletEighthXml(g, tuplet: 'stop')}
  <note>$g<duration>12</duration><voice>1</voice><type>quarter</type></note>
</measure>'''),
          width: 60,
        )
        .systems
        .single
        .staves
        .single;
    final bracket = staff.elements
        .where((element) => element.role == ElementRole.tuplet)
        .map((element) => element.bounds)
        .reduce((a, b) => a.expandToInclude(b));
    final rest = staff.elements
        .singleWhere((element) => element.role == ElementRole.rest)
        .bounds;
    final heads = [
      for (final element in staff.elements)
        if (element.role == ElementRole.notehead) element.bounds,
    ]..sort((a, b) => a.left.compareTo(b.left));
    expect(bracket.left, closeTo(rest.left, 0.2));
    expect(bracket.right, closeTo(heads[1].right, 0.2));
    // Over the rest and the notes, or under them, and not through either.
    expect(bracket.overlaps(rest), isFalse);
    expect(bracket.overlaps(heads[0]), isFalse);
  });

  test('a tuplet that begins on a rest the file hides has its bracket', () {
    // Two notes of a triplet and a rest that is not printed, which keeps
    // its place all the same. There was no rest to begin the bracket over,
    // and neither the bracket nor the number was drawn: two eighths in the
    // time of one quarter.
    final part = Part(id: 'P1', name: 'Flute');
    final measure = Measure(number: '1');
    measure.attributes
      ..time = TimeSignature.simple(2, 4)
      ..clefs[1] = Clef.treble;
    const eighthOfThree = RhythmicDuration(
      NoteType.eighth,
      timeModification: TimeModification.triplet,
    );
    final rest = Rest(
      position: Fraction.zero,
      rhythm: eighthOfThree,
      printObject: false,
    );
    final notes = [
      for (final twelfth in const [1, 2])
        Chord(
          position: Fraction(twelfth, 12),
          rhythm: eighthOfThree,
          notes: [Note(pitch: Pitch.parse('A4'))],
        ),
    ];
    measure
      ..add(rest)
      ..add(notes.first)
      ..add(notes.last)
      ..add(
        Rest(
          position: Fraction(1, 4),
          rhythm: const RhythmicDuration(NoteType.quarter),
        ),
      );
    part
      ..measures.add(measure)
      ..spanners.add(Tuplet(start: rest, end: notes.last));

    final system = LayoutEngine(
      font: font,
    ).layout(Score(parts: [part]), width: 60).systems.single;
    final staff = system.staves.single;
    final drawn = staff.elements
        .where((element) => element.role == ElementRole.tuplet)
        .toList();
    expect(drawn.whereType<TextElement>().single.text, '3');
    final bracket = drawn
        .map((element) => element.bounds)
        .reduce((a, b) => a.expandToInclude(b));
    final heads = [
      for (final element in staff.elements)
        if (element.role == ElementRole.notehead) element.bounds,
    ]..sort((a, b) => a.left.compareTo(b.left));
    // From where the rest would be to the last of the notes.
    expect(
      bracket.left,
      closeTo(system.measures.single.xFor(Fraction.zero), 0.2),
    );
    expect(bracket.right, closeTo(heads.last.right, 0.2));
    expect(bracket.overlaps(heads.first), isFalse);
  });

  test('a chord to be spread carries the sign that says so', () {
    final part = Part(id: 'P1', name: 'Piano');
    final measure = Measure(number: '1');
    measure.attributes
      ..time = TimeSignature.simple(2, 4)
      ..clefs[1] = Clef.treble;
    final chord = Chord(
      position: Fraction.zero,
      rhythm: const RhythmicDuration(NoteType.half),
      notes: [
        for (final pitch in const ['C5', 'E5', 'A5'])
          Note(pitch: Pitch.parse(pitch)),
      ],
    )..arpeggiate = true;
    measure.add(chord);
    part.measures.add(measure);

    final built = LayoutEngine(
      font: font,
    ).layout(Score(parts: [part]), width: 60);
    final staff = built.systems.single.staves.single;
    final wave = staff.elements
        .where((element) => element.role == ElementRole.arpeggio)
        .toList();
    final heads = staff.elements
        .where((element) => element.role == ElementRole.notehead)
        .toList();

    // Drawn as a run of the font's own segments rather than one of them
    // stretched, so a taller chord is given more waves and not longer ones.
    expect(wave.length, greaterThan(1));
    final sizes = wave.map((e) => (e as GlyphElement).size.height).toSet();
    expect(sizes, hasLength(1), reason: 'the waves are all one size');

    final box = wave
        .map((element) => element.bounds)
        .reduce((a, b) => a.expandToInclude(b));

    // Down the left of the chord, reaching from the lowest note to the
    // highest, and inside the measure rather than pushed out of it.
    expect(
      box.right,
      lessThanOrEqualTo(heads.map((h) => h.bounds.left).reduce(math.min)),
    );
    expect(box.top, lessThan(heads.map((h) => h.bounds.top).reduce(math.min)));
    expect(
      box.bottom,
      greaterThan(heads.map((h) => h.bounds.bottom).reduce(math.max) - 0.1),
    );
    expect(box.left, greaterThan(0));
  });

  group('the sign of a chord to be spread, or not to be', () {
    Chord sixteenth(Fraction position, List<String> pitches) => Chord(
      position: position,
      rhythm: const RhythmicDuration(NoteType.sixteenth),
      notes: [
        for (final pitch in pitches)
          Note(
            pitch: Pitch.parse(pitch),
            accidental: pitch.contains('#')
                ? const Accidental(AccidentalType.sharp)
                : null,
          ),
      ],
    );

    /// A sixteenth and then [chord], which is as close as two notes are
    /// written: the first has its stem down, and so no flag out to the right
    /// that would keep the chord at a distance.
    StaffLayout staffWith(Chord chord) {
      final measure = Measure(number: '1');
      measure.attributes
        ..time = TimeSignature.simple(2, 4)
        ..clefs[1] = Clef.treble;
      measure
        ..add(sixteenth(Fraction.zero, const ['D5']))
        ..add(chord);
      final part = Part(id: 'P1', name: 'Guitar')..measures.add(measure);
      return LayoutEngine(
        font: font,
      ).layout(Score(parts: [part]), width: 60).systems.single.staves.single;
    }

    Rect boxOf(StaffLayout staff, ElementRole role, {Chord? owner}) => staff
        .elements
        .where(
          (element) =>
              element.role == role &&
              (owner == null || identical(element.owner, owner)),
        )
        .map((element) => element.bounds)
        .reduce((a, b) => a.expandToInclude(b));

    for (final (name, spread) in [
      ('wavy line of a spread chord', true),
      ('bracket of a chord that is not spread', false),
    ]) {
      test('the $name stands before its accidentals', () {
        // Set against the place the chord stands at, where the accidentals
        // are, it was drawn down the middle of them.
        final chord = sixteenth(Fraction(1, 16), const [
          'F#4',
          'A4',
          'C#5',
          'E5',
        ]);
        if (spread) {
          chord.arpeggiate = true;
        } else {
          chord.nonArpeggiate = true;
        }
        final staff = staffWith(chord);
        final sign = boxOf(staff, ElementRole.arpeggio);
        final accidentals = boxOf(staff, ElementRole.accidental);
        final heads = boxOf(staff, ElementRole.notehead, owner: chord);
        expect(sign.right, lessThan(accidentals.left));
        expect(accidentals.left - sign.right, lessThan(0.6));
        expect(accidentals.right, lessThanOrEqualTo(heads.left));
        // And the measure has the room for the one after the other: the
        // sign is not back over the note before.
        final before = staff.elements.firstWhere(
          (element) =>
              element.role == ElementRole.notehead &&
              !identical(element.owner, chord),
        );
        expect(sign.left, greaterThan(before.bounds.right));
      });
    }

    test('stands before a notehead on the far side of the stem', () {
      // A second under a down stem puts its lower note to the left of where
      // the chord stands.
      final chord = sixteenth(Fraction(1, 16), const ['C5', 'D5', 'G5'])
        ..arpeggiate = true;
      final staff = staffWith(chord);
      final sign = boxOf(staff, ElementRole.arpeggio);
      final heads = boxOf(staff, ElementRole.notehead, owner: chord);
      expect(heads.width, greaterThan(2));
      expect(sign.right, lessThan(heads.left));
      expect(heads.left - sign.right, lessThan(0.6));
    });
  });

  test('the showcase spreads a chord that has an accidental', () {
    for (final built in [layout, wide]) {
      final staff = built.systems.last.staves.firstWhere(
        (staff) => staff.elements.any((e) => e.role == ElementRole.arpeggio),
      );
      final sign = staff.elements
          .where((element) => element.role == ElementRole.arpeggio)
          .map((element) => element.bounds)
          .reduce((a, b) => a.expandToInclude(b));
      final chord = staff.elements
          .firstWhere((element) => element.role == ElementRole.arpeggio)
          .owner;
      final natural = staff.elements.singleWhere(
        (element) =>
            element.role == ElementRole.accidental &&
            identical(element.owner, chord),
      );
      expect(
        (natural as GlyphElement).glyph,
        NotationGlyphs.accidental(AccidentalType.natural),
      );
      expect(sign.right, lessThan(natural.bounds.left));
      // And level with it, which is why it has to.
      expect(sign.top, lessThan(natural.bounds.bottom));
      expect(sign.bottom, greaterThan(natural.bounds.top));
    }
  });

  test('a grace note ends before the accidental of the note after it', () {
    // The run was laid straight before the head of the note it leads into,
    // which is where that note's accidental stands.
    final part = Part(id: 'P1', name: 'Piano');
    final measure = Measure(number: '1');
    measure.attributes
      ..time = TimeSignature.simple(2, 4)
      ..clefs[1] = Clef.treble;
    measure
      ..add(
        Chord(
          position: Fraction.zero,
          rhythm: const RhythmicDuration(NoteType.quarter),
          notes: [Note(pitch: Pitch.parse('A4'))],
        ),
      )
      ..add(
        Chord(
          position: Fraction(1, 4),
          rhythm: const RhythmicDuration(NoteType.eighth),
          grace: const GraceInfo(),
          notes: [Note(pitch: Pitch.parse('B4'))],
        ),
      )
      ..add(
        Chord(
          position: Fraction(1, 4),
          rhythm: const RhythmicDuration(NoteType.quarter),
          notes: [
            Note(
              pitch: Pitch.parse('C#5'),
              accidental: const Accidental(AccidentalType.sharp),
            ),
          ],
        ),
      );
    part.measures.add(measure);

    final staff = LayoutEngine(
      font: font,
    ).layout(Score(parts: [part]), width: 60).systems.single.staves.single;
    final sharp = staff.elements.singleWhere(
      (element) => element.role == ElementRole.accidental,
    );
    final heads =
        staff.elements
            .where((element) => element.role == ElementRole.notehead)
            .toList()
          ..sort((a, b) => a.bounds.left.compareTo(b.bounds.left));
    expect(heads, hasLength(3));
    expect((heads[1].owner! as Chord).isGrace, isTrue);
    expect(heads[1].bounds.right, lessThan(sharp.bounds.left));
    expect(heads[1].bounds.left, greaterThan(heads[0].bounds.right));
    expect(sharp.bounds.right, lessThanOrEqualTo(heads[2].bounds.left));
  });

  test('a run of grace notes is given room for all of them', () {
    // They are laid backwards from the beat one after another, and the room
    // asked for was the widest of them rather than what they add up to, so a
    // flourish of three at the head of a measure was drawn over the clef.
    final part = Part(id: 'P1', name: 'Piano');
    final measure = Measure(number: '1');
    measure.attributes
      ..time = TimeSignature.simple(2, 4)
      ..clefs[1] = Clef.bass;
    for (final pitch in const ['A2', 'C3', 'E3']) {
      measure.add(
        Chord(
          position: Fraction.zero,
          rhythm: const RhythmicDuration(NoteType.thirtySecond),
          grace: const GraceInfo(),
          notes: [Note(pitch: Pitch.parse(pitch))],
        ),
      );
    }
    measure.add(
      Chord(
        position: Fraction.zero,
        rhythm: const RhythmicDuration(NoteType.quarter),
        notes: [Note(pitch: Pitch.parse('A3'))],
      ),
    );
    part.measures.add(measure);

    final built = LayoutEngine(
      font: font,
    ).layout(Score(parts: [part]), width: 60);
    final staff = built.systems.single.staves.single;
    final furniture = staff.elements.where(
      (element) =>
          element.role == ElementRole.clef ||
          element.role == ElementRole.keySignature ||
          element.role == ElementRole.timeSignature,
    );
    final graces = staff.elements.where(
      (element) =>
          element.role == ElementRole.notehead &&
          (element.owner as Chord?)?.isGrace == true,
    );
    expect(graces, hasLength(3));
    for (final grace in graces) {
      for (final sign in furniture) {
        expect(
          grace.bounds.left,
          greaterThan(sign.bounds.right),
          reason: 'a grace note was drawn over the ${sign.role.name}',
        );
      }
    }

    // And they read left to right in the order they are written, so the last
    // of them is the one nearest the note it leads into. Laid the other way
    // round the flourish runs backwards into the barline before it.
    final written = measure.events
        .whereType<Chord>()
        .where((chord) => chord.isGrace)
        .toList();
    final drawn = graces.toList()
      ..sort((a, b) => a.bounds.left.compareTo(b.bounds.left));
    for (var i = 0; i < written.length; i++) {
      expect(
        identical(drawn[i].owner, written[i]),
        isTrue,
        reason: 'the grace notes were laid out backwards',
      );
    }

    // All of them inside their own measure.
    final slot = built.systems.single.measures.single;
    for (final grace in graces) {
      expect(grace.bounds.left, greaterThan(slot.left));
      expect(grace.bounds.right, lessThan(slot.right));
    }
  });

  test('a mark reports the box it actually covers', () {
    // Everything that places itself clear of something else asks that thing
    // for its box, so a box that is wrong is wrong twice over: a fermata is
    // drawn entirely above the point it is placed from, was reported as though
    // it straddled it, and a segno set clear of it was set half a space too
    // low — straight across it. Nothing that compares boxes can catch that,
    // because both boxes agree; only the font can say.
    var checked = 0;
    for (final staff in showcaseStaves()) {
      for (final element in staff.elements) {
        if (element is! GlyphElement) continue;
        if (!_placedByItsEdge(element.role)) continue;
        checked++;
        expect(
          element.bounds.top,
          closeTo(
            element.origin.dy -
                metrics.glyphTop(element.glyph) * element.scaleY,
            0.01,
          ),
          reason: '${element.role.name} ${element.glyph.name}',
        );
      }
    }
    expect(checked, greaterThan(0));
  });

  test('the hairpins of one part share a height', () {
    // One crescendo under each hand of the piano. They belong to the piano,
    // and two of them at two heights is what it looks like when each staff
    // places its own.
    // A hairpin is two lines, and a crescendo and a diminuendo are mirror
    // images, so it is the middle of the pair that has to line up.
    final middles = <Object, ({double top, double bottom})>{};
    final staves = <int>{};
    for (final staff in wide.systems.single.staves) {
      if (staff.part.name != 'Piano') continue;
      for (final element in staff.elements) {
        if (element.role != ElementRole.wedge) continue;
        staves.add(staff.staffNumber);
        final key = element.source!;
        final seen = middles[key];
        middles[key] = (
          top: seen == null
              ? element.bounds.top
              : math.min(seen.top, element.bounds.top),
          bottom: seen == null
              ? element.bounds.bottom
              : math.max(seen.bottom, element.bounds.bottom),
        );
      }
    }
    expect(middles, hasLength(2), reason: 'a crescendo and a diminuendo');
    expect(staves, {2}, reason: 'both are drawn under the lower staff');
    expect(
      middles.values
          .map((box) => ((box.top + box.bottom) / 2).toStringAsFixed(2))
          .toSet(),
      hasLength(1),
      reason: 'every hairpin of the part is on the same line',
    );
  });

  test('hairpins that meet are all drawn, however many a line holds', () {
    // Ten measures of a crescendo that ends where a diminuendo begins: forty
    // directions under one staff. The two that stand at one place were drawn
    // in whichever order a sort left them, and past thirty-two of them a
    // hairpin was ended before it had begun and was not drawn at all.
    String wedge(String type) => '''
<direction placement="below"><direction-type>
  <wedge type="$type"/></direction-type></direction>''';
    final measures = [
      for (var number = 1; number <= 10; number++)
        '''
<measure number="$number">${number == 1 ? attributesXml() : ''}
  ${wedge('crescendo')}${noteXml('C4')}${noteXml('D4')}
  ${wedge('stop')}${wedge('diminuendo')}
  ${noteXml('E4')}${noteXml('F4')}${wedge('stop')}
</measure>''',
    ].join();
    final system = LayoutEngine(
      font: font,
      style: EngravingStyle.fromFont(font).copyWith(measuresPerSystem: 10),
    ).layout(scoreOfMeasures(measures), width: 600).systems.single;
    final hairpins = {
      for (final element in system.staves.single.elements)
        if (element.role == ElementRole.wedge) element.source,
    };
    expect(hairpins, hasLength(20));
    // And each where it is written: every one of them was begun a little
    // later than the one before it had been, and the last ran past the end
    // of the staff.
    final lines =
        system.staves.single.elements
            .whereType<PolygonElement>()
            .where((element) => element.role == ElementRole.wedge)
            .toList()
          ..sort((a, b) => a.points.first.dx.compareTo(b.points.first.dx));
    expect(
      lines.last.points.last.dx,
      lessThan(system.measures.last.musicRight + 0.01),
    );
    for (var i = 2; i < lines.length; i += 2) {
      expect(
        lines[i].points.first.dx,
        greaterThanOrEqualTo(lines[i - 1].points.last.dx),
      );
    }
  });

  group('a hairpin', () {
    String wedge(String type, {String attributes = '', String before = ''}) =>
        '''
<direction$attributes>$before<direction-type>
  <wedge type="$type"/></direction-type></direction>''';

    String dynamic(String mark) => '''
<direction placement="below"><direction-type>
  <dynamics><$mark/></dynamics></direction-type></direction>''';

    SystemLayout engrave(String measures, {int measuresPerSystem = 4}) =>
        LayoutEngine(
          font: font,
          style: EngravingStyle.fromFont(
            font,
          ).copyWith(measuresPerSystem: measuresPerSystem),
        ).layout(scoreOfMeasures(measures), width: 80).systems.first;

    /// The two lines of each hairpin on [staff], from left to right.
    List<List<PolygonElement>> hairpinsOf(StaffLayout staff) {
      final lines = <Object, List<PolygonElement>>{};
      for (final element in staff.elements.whereType<PolygonElement>()) {
        if (element.role != ElementRole.wedge) continue;
        (lines[element.source!] ??= []).add(element);
      }
      return lines.values.toList()..sort(
        (a, b) => a.first.points.first.dx.compareTo(b.first.points.first.dx),
      );
    }

    double leftOf(List<PolygonElement> hairpin) =>
        hairpin.first.points.first.dx;
    double rightOf(List<PolygonElement> hairpin) =>
        hairpin.first.points.last.dx;
    double openingAtLeftOf(List<PolygonElement> hairpin) =>
        (hairpin.first.points.first.dy - hairpin.last.points.first.dy).abs();
    double openingAtRightOf(List<PolygonElement> hairpin) =>
        (hairpin.first.points.last.dy - hairpin.last.points.last.dy).abs();

    List<double> noteXs(StaffLayout staff) => [
      for (final head in staff.elements.whereType<GlyphElement>())
        if (head.role == ElementRole.notehead) head.origin.dx,
    ]..sort();

    test('is drawn on the side its start is written on', () {
      // A file need not say of the end of a hairpin which side of the staff
      // it is on, and the programs that leave it out are read as saying
      // under. Each side then paired the starts and the ends it was given
      // itself: of two hairpins over a staff neither was drawn, and one
      // alone ran to the end of the line.
      final staff = engrave('''
<measure number="1">${attributesXml()}
  ${wedge('crescendo', attributes: ' placement="above"')}
  ${noteXml('C5')}${noteXml('D5')}${wedge('stop')}${noteXml('E5')}${noteXml('F5')}
</measure>
<measure number="2">
  ${wedge('diminuendo', attributes: ' placement="above"')}
  ${noteXml('C5')}${noteXml('D5')}${wedge('stop')}${noteXml('E5')}${noteXml('F5')}
</measure>
''').staves.single;
      final hairpins = hairpinsOf(staff);
      final notes = noteXs(staff);
      expect(hairpins, hasLength(2));
      for (final (index, hairpin) in hairpins.indexed) {
        expect(
          hairpin.every((line) => line.bounds.bottom < 0),
          isTrue,
          reason: 'over the staff',
        );
        expect(leftOf(hairpin), closeTo(notes[index * 4], 0.01));
        expect(rightOf(hairpin), greaterThan(notes[index * 4 + 1]));
        expect(rightOf(hairpin), lessThan(notes[index * 4 + 2]));
      }
    });

    test('that is not ended on its system goes on on the next', () {
      // The end of one that began on the system before had nothing to end
      // there, and the second half of the hairpin was left out. Where it is
      // broken a crescendo is open already, and opens further.
      final systems =
          LayoutEngine(
                font: font,
                style: EngravingStyle.fromFont(
                  font,
                ).copyWith(measuresPerSystem: 2),
              )
              .layout(
                scoreOfMeasures('''
<measure number="1">${attributesXml()}
  ${noteXml('C5', type: 'whole', duration: 16)}
</measure>
<measure number="2">
  ${noteXml('C5', type: 'half', duration: 8)}
  ${wedge('crescendo', attributes: ' placement="below"')}
  ${noteXml('D5', type: 'half', duration: 8)}
</measure>
<measure number="3">
  ${noteXml('C5', type: 'half', duration: 8)}
  ${wedge('stop')}
  ${noteXml('D5', type: 'half', duration: 8)}
</measure>
<measure number="4">
  ${noteXml('C5', type: 'whole', duration: 16)}
</measure>
'''),
                width: 80,
              )
              .systems;
      expect(systems, hasLength(2));
      final begun = hairpinsOf(systems.first.staves.single).single;
      final goesOn = hairpinsOf(systems.last.staves.single).single;

      expect(
        leftOf(begun),
        closeTo(noteXs(systems.first.staves.single)[2], 0.01),
      );
      expect(rightOf(begun), closeTo(systems.first.width, 0.01));
      expect(openingAtLeftOf(begun), 0);
      expect(openingAtRightOf(begun), greaterThan(0.3));

      final notes = noteXs(systems.last.staves.single);
      expect(leftOf(goesOn), lessThan(notes[0]));
      expect(rightOf(goesOn), greaterThan(notes[0]));
      expect(rightOf(goesOn), lessThan(notes[1]));
      expect(openingAtLeftOf(goesOn), greaterThan(0.3));
      expect(openingAtRightOf(goesOn), greaterThan(openingAtLeftOf(goesOn)));
    });

    test('begins and ends between two notes when it is written there', () {
      // A swell under one long note begins after the note has and ends
      // before it does. The moment had no place on the page of its own and
      // was given that of the note before it: this one was drawn from the
      // first half note to the second and not from a quarter past the one to
      // a quarter past the other.
      String at(int quarter, String direction) =>
          '<forward><duration>${quarter * 4}</duration></forward>'
          '$direction'
          '<backup><duration>${quarter * 4}</duration></backup>';
      final system = engrave('''
<measure number="1">${attributesXml()}
  ${at(1, wedge('crescendo', attributes: ' placement="below"'))}
  ${at(3, wedge('stop'))}
  ${noteXml('C5', type: 'half', duration: 8)}
  ${noteXml('D5', type: 'half', duration: 8)}
</measure>
''');
      final staff = system.staves.single;
      final notes = noteXs(staff);
      final hairpin = hairpinsOf(staff).single;
      expect(leftOf(hairpin), closeTo((notes[0] + notes[1]) / 2, 0.01));
      expect(
        rightOf(hairpin),
        closeTo((notes[1] + system.measures.single.musicRight) / 2, 0.01),
      );
    });

    test('and the dynamic it leads to are written on one line', () {
      // As most programs write it: the end of the crescendo, the forte and
      // the start of the diminuendo at one moment. The end was given a place
      // in the line as if it were a mark, so the forte after it was moved
      // down a line, and the hairpin after that along by its width.
      final staff = engrave('''
<measure number="1">${attributesXml()}
  ${dynamic('p')}${wedge('crescendo', attributes: ' placement="below"')}
  ${noteXml('C5')}${noteXml('D5')}
  ${wedge('stop')}${dynamic('f')}
  ${wedge('diminuendo', attributes: ' placement="below"')}
  ${noteXml('E5')}${noteXml('F5')}
</measure>
<measure number="2">
  ${wedge('stop')}${dynamic('p')}
  ${noteXml('C5', type: 'whole', duration: 16)}
</measure>
''').staves.single;
      final dynamics = staff.elements
          .whereType<GlyphElement>()
          .where((element) => element.role == ElementRole.dynamics)
          .toList();
      expect(dynamics, hasLength(3));
      expect(
        dynamics
            .map(
              (mark) => (mark.origin.dy - metrics.glyphBottom(mark.glyph))
                  .toStringAsFixed(2),
            )
            .toSet(),
        hasLength(1),
        reason: 'the three dynamics stand on one line',
      );

      final hairpins = hairpinsOf(staff);
      expect(hairpins, hasLength(2));
      expect(leftOf(hairpins[0]), greaterThan(dynamics[0].bounds.right));
      expect(rightOf(hairpins[0]), lessThan(dynamics[1].bounds.left));
      expect(leftOf(hairpins[1]), greaterThan(dynamics[1].bounds.right));
      expect(rightOf(hairpins[1]), lessThan(dynamics[2].bounds.left));
    });

    test('is as wide as its open end says', () {
      // The width a file gives at the point of a hairpin is to be ignored,
      // and there are programs that write nought there for every crescendo:
      // it was read as the width of the whole and the hairpin drawn as one
      // flat line.
      List<PolygonElement> hairpinOf(String start, String stop) => hairpinsOf(
        engrave('''
<measure number="1">${attributesXml()}
  <direction placement="below"><direction-type>$start</direction-type></direction>
  ${noteXml('C5', type: 'half', duration: 8)}
  <direction><direction-type>$stop</direction-type></direction>
  ${noteXml('D5', type: 'half', duration: 8)}
</measure>
''').staves.single,
      ).single;

      final growing = hairpinOf(
        '<wedge type="crescendo" spread="0"/>',
        '<wedge type="stop" spread="20"/>',
      );
      expect(openingAtLeftOf(growing), 0);
      expect(openingAtRightOf(growing), closeTo(2, 0.01));

      final withoutWidth = hairpinOf(
        '<wedge type="crescendo" spread="0"/>',
        '<wedge type="stop"/>',
      );
      expect(openingAtRightOf(withoutWidth), closeTo(1.5, 0.01));

      final fading = hairpinOf(
        '<wedge type="diminuendo" spread="20"/>',
        '<wedge type="stop" spread="0"/>',
      );
      expect(openingAtLeftOf(fading), closeTo(2, 0.01));
      expect(openingAtRightOf(fading), 0);
    });

    test('begins after the words it is written with', () {
      // "cresc." and the hairpin that shows how far it goes, in one
      // direction: the hairpin was begun where the direction is and drawn
      // through the word.
      final system = engrave('''
<measure number="1">${attributesXml()}
  ${wedge('crescendo', attributes: ' placement="below"', before: '<direction-type><words>cresc.</words></direction-type>')}
  ${noteXml('C5', type: 'half', duration: 8)}
  ${noteXml('D5', type: 'half', duration: 8)}
</measure>
<measure number="2">
  ${noteXml('C5', type: 'whole', duration: 16)}
</measure>
<measure number="3">
  ${noteXml('C5', type: 'whole', duration: 16)}${wedge('stop')}
</measure>
''');
      final staff = system.staves.single;
      final word = staff.elements.whereType<TextElement>().singleWhere(
        (element) => element.text == 'cresc.',
      );
      final hairpin = hairpinsOf(staff).single;
      expect(leftOf(hairpin), greaterThan(word.bounds.right));
      expect(
        rightOf(hairpin),
        closeTo(system.measures.last.musicRight, 0.01),
      );
    });

    test('is not drawn shorter than it can be read', () {
      // Between a piano and the forte on the very next note there is no
      // room for one. Begun after the piano it would end before it began,
      // and nothing was drawn of it.
      final staff = engrave('''
<measure number="1">${attributesXml()}
  ${dynamic('pp')}${wedge('crescendo', attributes: ' placement="below"')}
  ${noteXml('C5', type: '16th', duration: 1)}
  ${wedge('stop')}${dynamic('ff')}
  ${noteXml('D5', type: '16th', duration: 1)}
  ${noteXml('E5', type: 'eighth', duration: 2)}
  ${noteXml('F5', dots: 1, type: 'half', duration: 12)}
</measure>
''').staves.single;
      final hairpin = hairpinsOf(staff).single;
      expect(rightOf(hairpin) - leftOf(hairpin), greaterThanOrEqualTo(2));
      final marks = [
        for (final element in staff.elements)
          if (element.role == ElementRole.dynamics) element.bounds,
      ];
      for (final mark in marks) {
        for (final line in hairpin) {
          expect(line.bounds.overlaps(mark), isFalse);
        }
      }
    });
  });
}

/// The marks that are placed by an edge of their own box rather than by the
/// middle of it, and so cannot be described by a height alone.
bool _placedByItsEdge(ElementRole role) => switch (role) {
  ElementRole.fermata ||
  ElementRole.articulation ||
  ElementRole.ornament ||
  ElementRole.dynamics ||
  ElementRole.chordSymbol => true,
  _ => false,
};
