import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songbird_music_notation/songbird_music_notation.dart';
import 'package:songbird_musicxml/songbird_musicxml.dart';
import 'package:songbird_score/songbird_score.dart';
import 'package:songbird_smufl/songbird_smufl.dart';

String _read(String name) {
  for (final prefix in const ['', 'packages/songbird_music_notation/']) {
    final file = File('${prefix}test/data/$name');
    if (file.existsSync()) return file.readAsStringSync();
  }
  throw StateError('fixture "$name" not found');
}

/// The chord symbols above a staff.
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

  Score greensleeves() =>
      const MusicXmlReader().read(_read('greensleeves.musicxml'));

  test('a chord symbol is read out of a file', () {
    final score = greensleeves();
    final harmonies = [
      for (final measure in score.parts.first.measures)
        ...measure.events.whereType<Harmony>(),
    ];
    expect(harmonies, hasLength(8));

    final first = harmonies.first;
    expect(first.root.step, Step.a);
    expect(first.kind, ChordKind.minor);
    expect(first.suffix, 'm');

    // The one written over a bass note.
    final slash = harmonies.firstWhere((h) => h.bass != null);
    expect(slash.root.step, Step.e);
    expect(slash.kind, ChordKind.dominant);
    expect(slash.bass!.step, Step.g);
    expect(slash.bass!.alter, 1);
  });

  test('and written back out again', () {
    final score = greensleeves();
    final xml = const MusicXmlWriter().write(score);
    expect(xml, contains('<harmony>'));

    final again = const MusicXmlReader().read(xml);
    final before = [
      for (final measure in score.parts.first.measures)
        ...measure.events.whereType<Harmony>(),
    ];
    final after = [
      for (final measure in again.parts.first.measures)
        ...measure.events.whereType<Harmony>(),
    ];
    expect(after, hasLength(before.length));
    for (var i = 0; i < before.length; i++) {
      expect(after[i].root, before[i].root);
      expect(after[i].kind, before[i].kind);
      expect(after[i].bass, before[i].bass);
    }
  });

  test('transposing a part takes its chord symbols with it', () {
    // A part moved up while its symbols stayed behind is telling a player two
    // different things at once.
    final score = greensleeves();
    final harmonies = [
      for (final measure in score.parts.first.measures)
        ...measure.events.whereType<Harmony>(),
    ];
    final roots = harmonies.map((h) => h.root.step).toList();

    score.transpose(Interval.chromatic(2));
    expect(harmonies.map((h) => h.root.step), isNot(roots));
    expect(harmonies.first.root.step, Step.b);
    expect(harmonies.firstWhere((h) => h.bass != null).bass!.step, Step.a);
  });

  group('drawing', () {
    late ScoreLayout layout;

    setUp(() {
      layout = LayoutEngine(font: font).layout(greensleeves(), width: 400);
    });

    test('every symbol is drawn, on the staff it belongs to', () {
      final voice = layout.systems.first.staves.first;
      final symbols = voice.elements
          .whereType<TextElement>()
          .where((element) => element.role == ElementRole.chordSymbol)
          .toList();
      // A letter for each, and a suffix for the ones that have one.
      expect(symbols.map((s) => s.text), containsAll(['A', 'C', 'E']));
      expect(symbols.map((s) => s.text), contains('m'));
      expect(symbols.map((s) => s.text), contains('/G'));
    });

    test('a sharp in a symbol comes from the music font', () {
      // Written as a character it is missing from most text faces, and drawn
      // at the size of a letter by the ones that have it.
      final voice = layout.systems.first.staves.first;
      final accidentals = voice.elements.whereType<GlyphElement>().where(
        (element) => element.role == ElementRole.chordSymbol,
      );
      expect(accidentals, isNotEmpty);
      expect(accidentals.first.scale, lessThan(1));
    });

    test('they run along one line above the staff', () {
      final voice = layout.systems.first.staves.first;
      final symbols = voice.elements.whereType<TextElement>().where(
        (element) => element.role == ElementRole.chordSymbol,
      );
      final baselines = symbols
          .map((s) => s.origin.dy.toStringAsFixed(3))
          .toSet();
      expect(baselines, hasLength(1), reason: 'a chart is read as a row');
      expect(
        symbols.first.origin.dy,
        lessThan(voice.geometry.lineY(voice.geometry.lineCount)),
        reason: 'above the staff',
      );
    });

    test('the other marks stack outside them', () {
      // Chord symbols sit closest to the staff; a tempo mark goes above them.
      final voice = layout.systems.first.staves.first;
      final chord = voice.elements.firstWhere(
        (element) => element.role == ElementRole.chordSymbol,
      );
      final words = voice.elements.whereType<TextElement>().firstWhere(
        (element) => element.text == 'Andante',
      );
      expect(words.bounds.bottom, lessThanOrEqualTo(chord.bounds.top));
    });
  });

  group('symbols over short notes', () {
    /// A measure of eighths with one of [symbols] over each of the first of
    /// them, a null leaving its eighth bare, followed by a measure that opens
    /// with a symbol of its own.
    Score chart(List<String?> symbols) {
      final part = Part(id: 'P1', name: 'Guitar');
      final first = Measure(number: '1');
      first.attributes
        ..time = TimeSignature.simple(4, 4)
        ..clefs[1] = Clef.treble;
      for (var i = 0; i < 8; i++) {
        first.add(
          Chord(
            position: Fraction(i, 8),
            rhythm: const RhythmicDuration(NoteType.eighth),
            notes: [Note(pitch: Pitch.parse('C5'))],
          ),
        );
      }
      for (final (index, symbol) in symbols.indexed) {
        if (symbol == null) continue;
        first.add(Harmony.parseSymbol(symbol, position: Fraction(index, 8))!);
      }
      final second = Measure(number: '2')
        ..add(Harmony.parseSymbol('Am', position: Fraction.zero)!)
        ..add(
          Chord(
            position: Fraction.zero,
            rhythm: const RhythmicDuration(NoteType.whole),
            notes: [Note(pitch: Pitch.parse('C5'))],
          ),
        );
      part.measures.addAll([first, second]);
      return Score(parts: [part]);
    }

    /// The box round everything drawn for each symbol, from left to right.
    List<Rect> boxesOf(StaffLayout staff) {
      final boxes = <Object, Rect>{};
      for (final element in staff.elements) {
        if (element.role != ElementRole.chordSymbol) continue;
        final harmony = element.source!;
        final seen = boxes[harmony];
        boxes[harmony] = seen == null
            ? element.bounds
            : seen.expandToInclude(element.bounds);
      }
      return boxes.values.toList()..sort((a, b) => a.left.compareTo(b.left));
    }

    const long = ['C#m7b5', 'F#maj7', 'Bbm7', 'Ebmaj7', 'Abdim7', 'Dbsus4'];

    test('are given the room to be read one at a time', () {
      // Spaced for the notes alone, eighths stand closer together than the
      // names over them are wide, and the names run into one another.
      for (final width in const [60.0, 120.0, 400.0]) {
        final system = LayoutEngine(
          font: font,
        ).layout(chart(long), width: width).systems.first;
        final boxes = boxesOf(system.staves.single);
        expect(boxes.length, greaterThanOrEqualTo(long.length));
        for (var i = 1; i < boxes.length; i++) {
          expect(
            boxes[i].left - boxes[i - 1].right,
            greaterThan(0.3),
            reason: 'symbols ${i - 1} and $i on a page $width wide',
          );
        }
      }
    });

    test('are still each over the note they are written at', () {
      final built = LayoutEngine(font: font).layout(chart(long), width: 400);
      final system = built.systems.single;
      final boxes = boxesOf(system.staves.single);
      final slot = system.measures.first;
      for (var i = 0; i < long.length; i++) {
        expect(boxes[i].left, closeTo(slot.xFor(Fraction(i, 8)), 0.01));
      }
    });

    test('the last of a measure ends before the next measure begins', () {
      final built =
          LayoutEngine(
            font: font,
          ).layout(
            chart(['C', 'C', 'C', 'C', 'C', 'C', 'C', 'F#m7b5']),
            width: 400,
          );
      final system = built.systems.single;
      final boxes = boxesOf(system.staves.single);
      expect(boxes, hasLength(9));
      // The one over the last eighth, and the one that opens measure two.
      expect(boxes[7].right, lessThan(boxes[8].left));
      expect(boxes[7].right, lessThan(system.measures.first.right));
    });

    test('are each given a place in a measure nobody plays in', () {
      // A lead sheet may give the chords of a measure and no notes for it.
      // The last of them is written at the latest moment the measure holds,
      // and for being there it was drawn over the one before it.
      final part = Part(id: 'P1', name: 'Guitar');
      final measure = Measure(number: '1');
      measure.attributes
        ..time = TimeSignature.simple(4, 4)
        ..clefs[1] = Clef.treble;
      for (final (beat, symbol) in ['Dm7', 'G7', 'Cmaj7', 'A7'].indexed) {
        measure.add(Harmony.parseSymbol(symbol, position: Fraction(beat, 4))!);
      }
      part.measures.add(measure);
      final system = LayoutEngine(
        font: font,
      ).layout(Score(parts: [part]), width: 120).systems.single;
      final boxes = boxesOf(system.staves.single);
      expect(boxes, hasLength(4));
      for (var i = 1; i < boxes.length; i++) {
        expect(boxes[i].left - boxes[i - 1].right, greaterThan(0.3));
      }
      expect(boxes.last.right, lessThan(system.measures.single.right));
    });

    test('a measure that already has the room is left as it was', () {
      double widthOf(List<String?> symbols) => LayoutEngine(
        font: font,
      ).layout(chart(symbols), width: 400).systems.single.measures.first.width;
      // A short name on every beat fits between the beats as they are.
      expect(widthOf(['C', null, 'F', null, 'G', null, 'C']), widthOf([]));
      expect(widthOf(long), greaterThan(widthOf([])));
    });
  });

  test('"N.C." is written where the band is to stop playing', () {
    final part = Part(id: 'P1', name: 'Guitar');
    final measure = Measure(number: '1');
    measure.attributes
      ..time = TimeSignature.simple(4, 4)
      ..clefs[1] = Clef.treble;
    final harmony = Harmony.parseSymbol('N.C.', position: Fraction.zero)!;
    measure
      ..add(harmony)
      ..add(
        Chord(
          position: Fraction.zero,
          rhythm: const RhythmicDuration(NoteType.whole),
          notes: [Note(pitch: Pitch.parse('C5'))],
        ),
      );
    part.measures.add(measure);
    expect(harmony.kind, ChordKind.none);

    final staff = LayoutEngine(
      font: font,
    ).layout(Score(parts: [part]), width: 60).systems.single.staves.single;
    final written = staff.elements
        .whereType<TextElement>()
        .where((element) => element.role == ElementRole.chordSymbol)
        .map((element) => element.text)
        .join();
    // Not the root a file has to give such a chord, with nothing after it.
    expect(written, 'N.C.');
  });

  test('a symbol written on the lower staff of a part '
      'is drawn over the top one', () {
    // A file names the staff a symbol was entered on, and so does the editor:
    // the staff of the note that was selected.
    List<StaffLayout> stavesOfPianoWithSymbolOnStaff(int staff) {
      final piano = Part(id: 'P1', name: 'Piano');
      final measure = Measure(number: '1');
      measure.attributes
        ..time = TimeSignature.simple(4, 4)
        ..staves = 2
        ..clefs[1] = Clef.treble
        ..clefs[2] = Clef.bass;
      for (var hand = 1; hand <= 2; hand++) {
        measure.add(
          Chord(
            position: Fraction.zero,
            rhythm: const RhythmicDuration(NoteType.whole),
            staff: hand,
            notes: [Note(pitch: Pitch.parse(hand == 1 ? 'E5' : 'C3'))],
          ),
        );
      }
      measure.add(
        Harmony(
          position: Fraction.zero,
          root: const Pitch(Step.c, 4),
          kind: ChordKind.minorSeventh,
          staff: staff,
        ),
      );
      piano.measures.add(measure);
      return LayoutEngine(
        font: font,
      ).layout(Score(parts: [piano]), width: 60).systems.single.staves;
    }

    List<TextElement> chordSymbolsOver(StaffLayout staff) => staff.elements
        .whereType<TextElement>()
        .where((element) => element.role == ElementRole.chordSymbol)
        .toList();

    final writtenOnUpper = stavesOfPianoWithSymbolOnStaff(1);
    final writtenOnLower = stavesOfPianoWithSymbolOnStaff(2);
    expect(chordSymbolsOver(writtenOnUpper[1]), isEmpty);
    expect(chordSymbolsOver(writtenOnLower[1]), isEmpty);
    final onUpper = chordSymbolsOver(writtenOnUpper[0]);
    final onLower = chordSymbolsOver(writtenOnLower[0]);
    expect(onUpper.map((symbol) => symbol.text).join(), 'Cm7');
    expect(onLower.map((symbol) => symbol.text).join(), 'Cm7');
    expect(onLower.first.origin, onUpper.first.origin);
  });
}
