import 'package:songbird_score/songbird_score.dart';
import 'package:test/test.dart';

Measure _measure() => Measure(number: '1');

void main() {
  group('reading a typed chord symbol', () {
    Harmony? parse(String text) =>
        Harmony.parseSymbol(text, position: Fraction.zero);

    test('a bare letter is a major chord', () {
      final harmony = parse('C')!;
      expect(harmony.root.step, Step.c);
      expect(harmony.root.alter, 0);
      expect(harmony.kind, ChordKind.major);
      expect(harmony.symbol, 'C');
    });

    test('sharps and flats belong to the root', () {
      expect(parse('F#')!.root.alter, 1);
      expect(parse('Bb')!.root.alter, -1);
      expect(parse('Cx')!.root.alter, 2);
      expect(parse('Bbb')!.root.alter, -2);
    });

    test('the quality follows the root', () {
      expect(parse('Am')!.kind, ChordKind.minor);
      expect(parse('G7')!.kind, ChordKind.dominant);
      expect(parse('Cmaj7')!.kind, ChordKind.majorSeventh);
      expect(parse('Dsus4')!.kind, ChordKind.suspendedFourth);
    });

    test('the spellings people actually type mean the same chord', () {
      for (final text in ['Am', 'Amin', 'A-']) {
        expect(parse(text)!.kind, ChordKind.minor, reason: text);
      }
      for (final text in ['Cmaj7', 'CM7', 'CMa7']) {
        expect(parse(text)!.kind, ChordKind.majorSeventh, reason: text);
      }
      expect(parse('Bø')!.kind, ChordKind.halfDiminished);
      expect(parse('Bo7')!.kind, ChordKind.diminishedSeventh);
    });

    test('a bass note comes after the slash', () {
      final harmony = parse('Cmaj7/E')!;
      expect(harmony.root.step, Step.c);
      expect(harmony.kind, ChordKind.majorSeventh);
      expect(harmony.bass!.step, Step.e);
      expect(harmony.symbol, 'Cmaj7/E');
    });

    test('a slash chord over an altered bass keeps the accidental', () {
      expect(parse('G/B')!.bass!.alter, 0);
      expect(parse('D/F#')!.bass!.alter, 1);
    });

    test('a quality nobody knows is kept exactly as typed', () {
      final harmony = parse('C7alt')!;
      expect(harmony.kind, ChordKind.other);
      expect(harmony.text, '7alt');
      expect(harmony.symbol, 'C7alt');
    });

    test('text that does not name a chord is refused', () {
      expect(parse(''), isNull);
      expect(parse('   '), isNull);
      expect(parse('H7'), isNull);
      expect(parse('hello'), isNull);
      expect(parse('C/H'), isNull);
    });

    test('a slash before a figure belongs to the quality', () {
      // The nine of a six-nine chord is no bass note.
      final harmony = parse('C6/9')!;
      expect(harmony.root.step, Step.c);
      expect(harmony.bass, isNull);
      expect(harmony.symbol, 'C6/9');
      // And a bass can still follow it.
      final overBass = parse('C6/9/E')!;
      expect(overBass.bass!.step, Step.e);
      expect(overBass.symbol, 'C6/9/E');
    });

    test('"N.C." is the chord that is no chord', () {
      // What a chart writes where the band stops: the one symbol that does
      // not begin with a note letter.
      for (final text in ['N.C.', 'NC', 'n.c.', 'N. C.', 'N.C']) {
        final harmony = parse(text)!;
        expect(harmony.kind, ChordKind.none, reason: text);
        expect(harmony.symbol, text, reason: 'kept as it was typed');
      }
      // Near enough to be a typo is still a typo.
      expect(parse('N'), isNull);
      expect(parse('NCC'), isNull);
    });

    test('a chord of no kind is never printed as its root', () {
      // A file has to give such a chord a root. Printed, it is a C major
      // chord where the music says there is none.
      final harmony = Harmony(
        position: Fraction.zero,
        root: const Pitch(Step.c, 4),
        kind: ChordKind.none,
      );
      expect(harmony.symbol, 'N.C.');
    });

    test('a symbol survives being written out and read back', () {
      for (final text in [
        'C',
        'F#m7',
        'Bbmaj7',
        'G/B',
        'Am7b5',
        'C7alt',
        'C6/9',
      ]) {
        final first = parse(text)!;
        final again = parse(first.symbol)!;
        expect(again.symbol, first.symbol, reason: text);
        expect(again.kind, first.kind, reason: text);
      }
    });
  });

  group('writing a chord symbol into a measure', () {
    late Score score;
    late Measure measure;
    late ScoreEditor editor;

    setUp(() {
      measure = _measure();
      score = Score(
        parts: [
          Part(id: 'P1', name: 'Chords', measures: [measure]),
        ],
      );
      editor = ScoreEditor(score);
    });

    Harmony? symbolInMeasure() =>
        measure.events.whereType<Harmony>().firstOrNull;

    test('writing where there was nothing adds one', () {
      editor.execute(
        SetChordSymbolCommand(
          measure: measure,
          position: Fraction.zero,
          symbol: 'Am7',
        ),
      );
      expect(symbolInMeasure()!.symbol, 'Am7');

      editor.undo();
      expect(symbolInMeasure(), isNull);

      editor.redo();
      expect(symbolInMeasure()!.symbol, 'Am7');
    });

    test('writing over one that is there changes it in place', () {
      editor
        ..execute(
          SetChordSymbolCommand(
            measure: measure,
            position: Fraction.zero,
            symbol: 'Am7',
          ),
        )
        ..execute(
          SetChordSymbolCommand(
            measure: measure,
            position: Fraction.zero,
            symbol: 'D7',
          ),
        );
      expect(measure.events.whereType<Harmony>(), hasLength(1));
      expect(symbolInMeasure()!.symbol, 'D7');

      editor.undo();
      expect(symbolInMeasure()!.symbol, 'Am7');
    });

    test('emptying the text removes the symbol', () {
      editor
        ..execute(
          SetChordSymbolCommand(
            measure: measure,
            position: Fraction.zero,
            symbol: 'Am7',
          ),
        )
        ..execute(
          SetChordSymbolCommand(
            measure: measure,
            position: Fraction.zero,
            symbol: '',
          ),
        );
      expect(symbolInMeasure(), isNull);

      editor.undo();
      expect(symbolInMeasure()!.symbol, 'Am7');
    });

    test('two beats hold two symbols of their own', () {
      editor
        ..execute(
          SetChordSymbolCommand(
            measure: measure,
            position: Fraction.zero,
            symbol: 'C',
          ),
        )
        ..execute(
          SetChordSymbolCommand(
            measure: measure,
            position: Fraction.half,
            symbol: 'G',
          ),
        );
      expect(
        measure.events.whereType<Harmony>().map((h) => h.symbol),
        ['C', 'G'],
      );
    });

    test('text that names no chord is refused before it is run', () {
      final command = SetChordSymbolCommand(
        measure: measure,
        position: Fraction.zero,
        symbol: 'not a chord',
      );
      expect(command.isValid, isFalse);
    });
  });
}
