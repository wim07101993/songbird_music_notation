import 'package:flutter_test/flutter_test.dart';
import 'package:songbird_music_notation/songbird_music_notation.dart';
import 'package:songbird_score/songbird_score.dart';

import 'support/showcase.dart';

/// Where the sharps and flats of a key signature stand on the staff.
///
/// They are not where their pitches happen to fall. Each clef has its own
/// pattern, settled by centuries of use, and a signature written any other
/// way looks like a misprint to anyone who reads that clef: the tenor clef
/// starts its sharps low so that they stay on the staff, the treble clef lets
/// its third sharp stand above the top line.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadShowcase);

  /// The staff positions of a signature of [fifths] in [clef], in the order
  /// they are written. The bottom line is 0 and the top line 8.
  List<int> positionsOf(Clef clef, int fifths) {
    final part = Part(id: 'P1', name: 'Part');
    final measure = Measure(number: '1');
    measure.attributes
      ..time = TimeSignature.simple(4, 4)
      ..clefs[1] = clef
      ..keys[1] = KeySignature(fifths: fifths);
    measure.add(Rest.wholeMeasure(measureDuration: Fraction.one));
    part.measures.add(measure);
    final staff = LayoutEngine(
      font: font,
    ).layout(Score(parts: [part]), width: 80).systems.single.staves.single;
    final signs =
        staff.elements
            .whereType<GlyphElement>()
            .where((element) => element.role == ElementRole.keySignature)
            .toList()
          ..sort((a, b) => a.origin.dx.compareTo(b.origin.dx));
    final bottom = staff.geometry.lineY(1);
    return [for (final sign in signs) ((bottom - sign.origin.dy) * 2).round()];
  }

  // As every engraver's reference gives them: F C G D A E B for the sharps,
  // B E A D G C F for the flats.
  const sharps = {
    'treble': [8, 5, 9, 6, 3, 7, 4],
    'bass': [6, 3, 7, 4, 1, 5, 2],
    'alto': [7, 4, 8, 5, 2, 6, 3],
    'tenor': [2, 6, 3, 7, 4, 8, 5],
  };
  const flats = {
    'treble': [4, 7, 3, 6, 2, 5, 1],
    'bass': [2, 5, 1, 4, 0, 3, -1],
    'alto': [3, 6, 2, 5, 1, 4, 0],
    'tenor': [5, 8, 4, 7, 3, 6, 2],
  };
  final clefs = {
    'treble': Clef.treble,
    'bass': Clef.bass,
    'alto': Clef.alto,
    'tenor': Clef.tenor,
  };

  for (final MapEntry(key: name, value: clef) in clefs.entries) {
    test('seven sharps in the $name clef', () {
      expect(positionsOf(clef, 7), sharps[name]);
    });

    test('seven flats in the $name clef', () {
      expect(positionsOf(clef, -7), flats[name]);
    });
  }

  test('a shorter signature is the beginning of the full one', () {
    for (final MapEntry(key: name, value: clef) in clefs.entries) {
      for (var count = 1; count < 7; count++) {
        expect(
          positionsOf(clef, count),
          sharps[name]!.sublist(0, count),
          reason: '$count sharps in the $name clef',
        );
        expect(
          positionsOf(clef, -count),
          flats[name]!.sublist(0, count),
          reason: '$count flats in the $name clef',
        );
      }
    }
  });

  test('a clef that sounds an octave away is written like the plain one', () {
    // The little 8 under a guitarist's or a tenor's clef moves the pitches,
    // not the pattern.
    expect(positionsOf(Clef.trebleOctaveDown, 7), sharps['treble']);
    expect(positionsOf(Clef.trebleOctaveDown, -7), flats['treble']);
  });

  test('the signature stays inside the staff or a step outside it', () {
    for (final clef in clefs.values) {
      for (final fifths in const [7, -7]) {
        for (final position in positionsOf(clef, fifths)) {
          expect(position, inInclusiveRange(-1, 9));
        }
      }
    }
  });
}
