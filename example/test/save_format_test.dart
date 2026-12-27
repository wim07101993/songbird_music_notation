import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:songbird_music_notation/songbird_music_notation.dart';
import 'package:songbird_notation_example/save_format.dart';
import 'package:songbird_score/demo.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ScoreController> controllerOf(int measures) async {
    final controller = ScoreController(
      score: measures == 0
          ? buildShowcaseScore()
          : buildOrchestralScore(measures: measures),
    )..setFont(await loadBravura());
    addTearDown(controller.dispose);
    return controller;
  }

  test('a score is saved in each format', () async {
    final controller = await controllerOf(0);
    final xml = await bytesToSave(controller, SaveFormat.musicXml);
    expect(utf8.decode(xml), contains('<score-partwise'));
    final pdf = await bytesToSave(controller, SaveFormat.pdf);
    expect(latin1.decode(pdf), startsWith('%PDF-'));
    final png = await bytesToSave(controller, SaveFormat.png);
    expect(png.take(4), [0x89, 0x50, 0x4E, 0x47]);
  });

  test('a PDF has only the parts that are shown', () async {
    final controller = await controllerOf(32);
    final all = await bytesToSave(controller, SaveFormat.pdf);
    controller.showOnlyParts([controller.score.parts.first]);
    final one = await bytesToSave(controller, SaveFormat.pdf);
    int pagesOf(List<int> pdf) =>
        RegExp('/Type /Page ').allMatches(latin1.decode(pdf)).length;
    expect(pagesOf(one), lessThan(pagesOf(all)));
  });

  test('a score that is too long for a picture is refused as one', () async {
    final controller = await controllerOf(128);
    expect(
      () => bytesToSave(controller, SaveFormat.png),
      throwsA(isA<ScoreTooLongForImage>()),
    );
  });
}
