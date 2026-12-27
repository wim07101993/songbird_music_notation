import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songbird_music_notation/songbird_music_notation.dart';
import 'package:songbird_score/demo.dart';
import 'package:songbird_score/songbird_score.dart';
import 'package:songbird_smufl/songbird_smufl.dart';

/// Everything [layout] draws, in the order it draws it and with where it
/// stands on the page.
List<String> drawnBy(ScoreLayout layout) => [
  'page ${layout.size}',
  for (final element in layout.headerElements)
    'header ${element.runtimeType} ${element.role.name} ${element.bounds}',
  for (final system in layout.systems) ...[
    'system at ${system.top}, ${system.height} high',
    for (final element in system.elements)
      '${element.runtimeType} ${element.role.name} ${element.bounds}',
    for (final staff in system.staves) ...[
      'staff ${staff.staffNumber} of ${staff.part.id} at ${staff.pageTop}',
      for (final element in staff.elements)
        '${element.runtimeType} ${element.role.name} ${element.bounds}',
    ],
  ],
];

/// Measuring a score once and laying it out to more than one width.
///
/// Most of what engraving a score costs is the same whatever the width of
/// the page, and the width is what changes with every frame of a window being
/// resized.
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

  group('a measured score', () {
    test('is laid out to any width as the score itself is', () {
      final score = buildShowcaseScore();
      final engine = LayoutEngine(font: font);
      final measured = engine.measure(score);
      expect(measured.score, same(score));
      // Wide, narrow and wide again: laying it out leaves it as it was.
      for (final width in const [120.0, 60.0, 90.0, 120.0]) {
        expect(
          drawnBy(engine.layoutMeasured(measured, width: width)),
          drawnBy(LayoutEngine(font: font).layout(score, width: width)),
          reason: 'at a width of $width',
        );
      }
    });

    test('is not laid out by an engine that did not measure it', () {
      // Another style gives a measure another width, and the room that was
      // measured would not be the room that is drawn in.
      final measured = LayoutEngine(font: font).measure(buildShowcaseScore());
      final other = LayoutEngine(
        font: font,
        style: const EngravingStyle(spacingWidth: 6),
      );
      expect(
        () => other.layoutMeasured(measured, width: 90),
        throwsArgumentError,
      );
    });
  });

  test('a measured score is not laid out once its score is a measure '
      'longer', () {
    // There is no room measured for the new measure, and the layout failed
    // somewhere in the middle of drawing it.
    final score = buildOrchestralScore(
      measures: 3,
      instruments: fullOrchestra.take(1).toList(),
    );
    final engine = LayoutEngine(font: font);
    final measured = engine.measure(score);
    expect(measured.scoreHasKeptItsMeasures, isTrue);

    score.parts.single.measures.add(Measure(number: '4'));
    expect(measured.scoreHasKeptItsMeasures, isFalse);
    expect(
      () => engine.layoutMeasured(measured, width: 90),
      throwsStateError,
    );
  });

  group('a controller', () {
    ScoreController controllerOf(Score score) =>
        ScoreController(score: score, font: font);

    test('draws a new width as a controller that starts at it does', () {
      final controller = controllerOf(buildShowcaseScore());
      addTearDown(controller.dispose);
      final fresh = controllerOf(buildShowcaseScore());
      addTearDown(fresh.dispose);

      controller.layoutFor(1200);
      expect(drawnBy(controller.layoutFor(700)), drawnBy(fresh.layoutFor(700)));
    });

    test('draws a new zoom as a controller that starts at it does', () {
      final controller = controllerOf(buildShowcaseScore());
      addTearDown(controller.dispose);
      final fresh = controllerOf(buildShowcaseScore())..zoom = 1.5;
      addTearDown(fresh.dispose);

      controller.layoutFor(1000);
      controller.zoom = 1.5;
      expect(
        drawnBy(controller.layoutFor(1000)),
        drawnBy(fresh.layoutFor(1000)),
      );
    });

    test('draws an edit at a new width', () {
      // What was measured of the score before the edit is of another score.
      final controller = controllerOf(buildShowcaseScore());
      addTearDown(controller.dispose);
      controller.layoutFor(1200);

      final part = controller.score.parts.first;
      final measuresBefore = part.measures.length;
      controller.execute(DeleteMeasuresCommand(index: 1));
      expect(part.measures, hasLength(measuresBefore - 1));

      final fresh = controllerOf(controller.score);
      addTearDown(fresh.dispose);
      expect(drawnBy(controller.layoutFor(700)), drawnBy(fresh.layoutFor(700)));
    });

    test('draws another score at a new width', () {
      final controller = controllerOf(buildShowcaseScore());
      addTearDown(controller.dispose);
      controller.layoutFor(1200);

      final other = buildOrchestralScore(measures: 3);
      controller.replaceScore(other);
      final fresh = controllerOf(other);
      addTearDown(fresh.dispose);
      expect(drawnBy(controller.layoutFor(700)), drawnBy(fresh.layoutFor(700)));
    });

    test('lets go of the system breaks of a score '
        'from the first time it draws one part of it alone', () {
      // The breaks are those of the full score. The engine that follows them
      // was taken before the controller saw that a part had been hidden, and
      // drew the part once more with them: a line of one measure, until the
      // window was resized.
      final score = buildOrchestralScore(
        measures: 6,
        instruments: fullOrchestra.take(2).toList(),
      );
      for (final part in score.parts) {
        for (final index in const [1, 2, 3]) {
          part.measures[index].printHint = const PrintHint(newSystem: true);
        }
      }
      final controller = controllerOf(score);
      addTearDown(controller.dispose);
      expect(
        controller.layoutFor(4000).systems.length,
        greaterThanOrEqualTo(4),
        reason: 'the full score follows its breaks',
      );

      controller.setPartVisible(score.parts.last, false);
      expect(controller.layoutFor(4000).systems, hasLength(1));
    });

    test('draws an edit that is undone, and done again, at a new width', () {
      final controller = controllerOf(buildShowcaseScore());
      addTearDown(controller.dispose);
      controller.layoutFor(1200);
      controller.execute(DeleteMeasuresCommand(index: 1));
      controller.layoutFor(1100);

      controller.undo();
      final undone = controllerOf(controller.score);
      addTearDown(undone.dispose);
      expect(
        drawnBy(controller.layoutFor(700)),
        drawnBy(undone.layoutFor(700)),
      );

      controller.redo();
      final redone = controllerOf(controller.score);
      addTearDown(redone.dispose);
      expect(
        drawnBy(controller.layoutFor(900)),
        drawnBy(redone.layoutFor(900)),
      );
    });

    test('draws what a command that failed half way left of the score', () {
      // The measure was taken out before the command threw, and what had
      // been measured of the score was kept all the same: at the next width
      // the notes of the last measure were missing from the page.
      final controller = controllerOf(buildShowcaseScore());
      addTearDown(controller.dispose);
      controller.layoutFor(1200);

      expect(
        () => controller.execute(
          CompositeCommand('fails half way', [
            DeleteMeasuresCommand(index: 1),
            _FailingCommand(),
          ]),
        ),
        throwsStateError,
      );
      final fresh = controllerOf(controller.score);
      addTearDown(fresh.dispose);
      expect(drawnBy(controller.layoutFor(700)), drawnBy(fresh.layoutFor(700)));
    });

    test(
      'engraves an edit once for a caller that asks for it at once',
      () async {
        // The editor says that the score has changed a moment after it has.
        // The layout a caller asked for in between was of the score as it is,
        // and was thrown away when the word came.
        final controller = controllerOf(buildShowcaseScore());
        addTearDown(controller.dispose);
        controller.layoutFor(1200);

        var announced = 0;
        controller.addListener(() => announced++);
        controller.execute(DeleteMeasuresCommand(index: 1));
        final engraved = controller.layoutFor(1200);
        await pumpEventQueue();

        expect(announced, 1);
        expect(controller.layoutFor(1200), same(engraved));
      },
    );

    test(
      'draws an edit made through its editor once that is announced',
      () async {
        final controller = controllerOf(buildShowcaseScore());
        addTearDown(controller.dispose);
        controller.layoutFor(1200);

        controller.execute(DeleteMeasuresCommand(index: 1));
        controller.editor.execute(DeleteMeasuresCommand(index: 1));
        await pumpEventQueue();

        final fresh = controllerOf(controller.score);
        addTearDown(fresh.dispose);
        expect(
          drawnBy(controller.layoutFor(700)),
          drawnBy(fresh.layoutFor(700)),
        );
      },
    );

    test('draws a score that was given a part behind its back', () {
      // A view that keeps its controller to itself leaves its caller no way
      // to say that the score has changed. What had been measured has no
      // place for the new part, and laying it out to the next width failed.
      final score = buildOrchestralScore(
        measures: 3,
        instruments: fullOrchestra.take(2).toList(),
      );
      final controller = controllerOf(score);
      addTearDown(controller.dispose);
      controller.layoutFor(1200);

      final another = buildOrchestralScore(
        measures: 3,
        instruments: fullOrchestra.skip(2).take(1).toList(),
      );
      score.parts.add(another.parts.single);

      final fresh = controllerOf(score);
      addTearDown(fresh.dispose);
      expect(drawnBy(controller.layoutFor(700)), drawnBy(fresh.layoutFor(700)));
    });
  });
}

class _FailingCommand extends EditCommand {
  @override
  String get label => 'fails';

  @override
  void apply(Score score) => throw StateError('nothing of this can be done');

  @override
  void revert(Score score) {}
}
