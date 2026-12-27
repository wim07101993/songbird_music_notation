import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songbird_music_notation/songbird_music_notation.dart';
import 'package:songbird_score/songbird_score.dart';
import 'package:songbird_smufl/songbird_smufl.dart';

/// Leaving a part out of the systems it has nothing to play in.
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

  /// A part with a measure for every entry of [plays]: a whole note where it
  /// is true and a measure of rest where it is not.
  Part partOf(String name, List<bool> plays, {int staves = 1}) {
    final part = Part(id: name, name: name, abbreviation: '$name.');
    for (var i = 0; i < plays.length; i++) {
      final measure = Measure(number: '${i + 1}');
      if (i == 0) {
        measure.attributes
          ..time = TimeSignature.simple(4, 4)
          ..staves = staves;
        for (var staff = 1; staff <= staves; staff++) {
          measure.attributes.clefs[staff] = Clef.treble;
        }
      }
      for (var staff = 1; staff <= staves; staff++) {
        // Only the first staff ever plays, so that the others show that the
        // staves of a part come and go together.
        measure.add(
          plays[i] && staff == 1
              ? Chord(
                  position: Fraction.zero,
                  rhythm: const RhythmicDuration(NoteType.whole),
                  notes: [Note(pitch: Pitch.parse('C5'))],
                )
              : Rest.wholeMeasure(
                  measureDuration: Fraction.one,
                  voice: staff,
                  staff: staff,
                ),
        );
      }
      part.measures.add(measure);
    }
    return part;
  }

  /// [score] engraved with one measure on every system.
  ScoreLayout engrave(Score score, {bool hideEmptyParts = true}) =>
      LayoutEngine(
        font: font,
        style: EngravingStyle(
          measuresPerSystem: 1,
          hideEmptyParts: hideEmptyParts,
        ),
      ).layout(score, width: 60);

  List<List<String>> stavesIn(ScoreLayout layout) => [
    for (final system in layout.systems)
      [for (final staff in system.staves) staff.part.name],
  ];

  List<String> textsIn(SystemLayout system, ElementRole role) => [
    for (final element in [
      ...system.elements,
      for (final staff in system.staves) ...staff.elements,
    ])
      if (element is TextElement && element.role == role) element.text,
  ];

  Score duet() => Score(
    parts: [
      partOf('Voice', [true, false, true]),
      partOf('Piano', [true, true, true], staves: 2),
    ],
  );

  test('every part is in every system unless asked otherwise', () {
    expect(const EngravingStyle().hideEmptyParts, isFalse);
    expect(
      stavesIn(engrave(duet(), hideEmptyParts: false)),
      everyElement(['Voice', 'Piano', 'Piano']),
    );
  });

  test('a part is left out of the systems it rests in, and only those', () {
    expect(stavesIn(engrave(duet())), [
      ['Voice', 'Piano', 'Piano'],
      ['Piano', 'Piano'],
      ['Voice', 'Piano', 'Piano'],
    ]);
  });

  test('the system closes up over the part that is not there', () {
    final whole = engrave(duet(), hideEmptyParts: false);
    final closed = engrave(duet());

    expect(closed.systems[1].height, lessThan(whole.systems[1].height));
    expect(closed.size.height, lessThan(whole.size.height));
    expect(
      closed.systems[1].staves.first.pageTop,
      closed.systems[1].top,
      reason: 'the piano is now the top of the system',
    );
  });

  test('a system nobody plays in keeps every part', () {
    final layout = engrave(
      Score(
        parts: [
          partOf('Voice', [true, false]),
          partOf('Flute', [true, false]),
        ],
      ),
    );
    expect(stavesIn(layout), everyElement(['Voice', 'Flute']));
  });

  test('rests shorter than a measure are rests all the same', () {
    final score = duet();
    score.parts.first.measures[1].events
      ..clear()
      ..addAll([
        for (var beat = 0; beat < 4; beat++)
          Rest(
            position: Fraction(beat, 4),
            rhythm: const RhythmicDuration(NoteType.quarter),
          ),
      ]);
    expect(stavesIn(engrave(score))[1], ['Piano', 'Piano']);
  });

  test('a part keeps its staves for what is written over its rests', () {
    for (final event in [
      Harmony(position: Fraction.zero, root: Pitch.parse('G4')),
      Direction(
        position: Fraction.zero,
        types: const [RehearsalDirection('B')],
      ),
    ]) {
      final score = duet();
      score.parts.first.measures[1].add(event);
      expect(
        stavesIn(engrave(score))[1],
        ['Voice', 'Piano', 'Piano'],
        reason: 'the $event would be lost',
      );
    }
  });

  test('a direction that prints nothing does not keep its part', () {
    // The end of a hairpin, of an 8va or of a bracket is drawn with what it
    // ends, from the line that began on; and a pedal mark is not drawn.
    for (final type in const <DirectionType>[
      WedgeDirection(WedgeType.stop),
      OctaveShiftDirection(OctaveShiftType.stop),
      BracketDirection(BracketType.stop),
      PedalDirection(PedalType.stop),
    ]) {
      final score = duet();
      score.parts.first.measures[1].add(
        Direction(position: Fraction.zero, types: [type]),
      );
      expect(
        stavesIn(engrave(score))[1],
        ['Piano', 'Piano'],
        reason: 'kept for a ${type.runtimeType} that ends something',
      );
    }
  });

  test('a note that is not printed does not keep its part', () {
    final score = duet();
    final measure = score.parts.first.measures[1];
    measure.events.clear();
    measure.add(
      Chord(
        position: Fraction.zero,
        rhythm: const RhythmicDuration(NoteType.whole),
        notes: [Note(pitch: Pitch.parse('C5'), printObject: false)],
      ),
    );
    expect(stavesIn(engrave(score))[1], ['Piano', 'Piano']);
  });

  test('the music begins after the keys of the parts that are there', () {
    // A clarinet in seven sharps beside a piano in none. In the system the
    // clarinet is left out of, the piano begins where it would in a score of
    // its own, not after the room of a key signature that is not printed.
    Score scoreOf({required bool withClarinet}) {
      final clarinet = partOf('Clarinet', [true, false]);
      clarinet.measures.first.attributes.keys[allStaves] = const KeySignature(
        fifths: 7,
      );
      return Score(
        parts: [
          if (withClarinet) clarinet,
          partOf('Piano', [true, true]),
        ],
      );
    }

    double firstNoteOf(SystemLayout system) => system.staves.last.elements
        .where((element) => element.role == ElementRole.notehead)
        .map((element) => element.bounds.left)
        .reduce(math.min);

    final both = engrave(scoreOf(withClarinet: true));
    final alone = engrave(scoreOf(withClarinet: false));
    expect(stavesIn(both)[1], ['Piano']);
    expect(firstNoteOf(both.systems[1]), firstNoteOf(alone.systems[1]));
    // With the clarinet in it, the key is what the music waits for.
    expect(
      firstNoteOf(both.systems[0]),
      greaterThan(firstNoteOf(alone.systems[0]) + 5),
    );
  });

  test('a part is named in full in the first system it is in', () {
    final layout = engrave(
      Score(
        parts: [
          partOf('Voice', [false, true, true]),
          partOf('Flute', [true, true, true]),
        ],
      ),
    );
    expect(
      [
        for (final system in layout.systems)
          textsIn(system, ElementRole.partName),
      ],
      [
        ['Flute'],
        ['Voice', 'Flute.'],
        ['Voice.', 'Flute.'],
      ],
    );
  });

  test('the endings of a part left out are drawn over the next one', () {
    final score = duet();
    // Written in the first part alone, which is where they are read from.
    score.parts.first.measures[1]
      ..leftBarline = Barline(
        ending: const Ending(numbers: [1], type: EndingType.start),
      )
      ..rightBarline = Barline(
        ending: const Ending(numbers: [1], type: EndingType.stop),
      );

    final layout = engrave(score);
    expect(stavesIn(layout)[1], ['Piano', 'Piano']);
    expect(textsIn(layout.systems[1], ElementRole.ending), ['1.']);
    expect(textsIn(layout.systems[2], ElementRole.ending), isEmpty);
  });

  test('turning it on in a controller engraves the score again', () {
    final controller = ScoreController(
      score: duet(),
      font: font,
      style: const EngravingStyle(measuresPerSystem: 1),
    );
    addTearDown(controller.dispose);
    expect(controller.layoutFor(600).systems[1].staves, hasLength(3));

    controller.style = controller.style.copyWith(hideEmptyParts: true);
    expect(controller.layoutFor(600).systems[1].staves, hasLength(2));
  });
}
