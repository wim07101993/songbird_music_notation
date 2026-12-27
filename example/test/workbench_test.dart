import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Step;
import 'package:songbird_notation_example/score_workbench.dart';

void main() {
  setUpAll(() async {
    final bytes = await rootBundle.load(
      'packages/songbird_smufl/assets/fonts/Bravura.otf',
    );
    await (FontLoader(
      'packages/songbird_smufl/Bravura',
    )..addFont(Future.value(bytes))).load();
  });

  // The bundle keeps what it is loading, on the clock of the test that asked
  // for it: left there, it never arrives in the next one.
  tearDown(rootBundle.clear);

  testWidgets('the save menu offers every format', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ScoreWorkbench()));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.save_alt));
    await tester.pumpAndSettle();
    for (final format in ['MusicXML', 'PDF', 'PNG image']) {
      expect(find.text('Save as $format'), findsOneWidget);
    }
  });

  testWidgets('the demo menu loads a generated orchestral score', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: ScoreWorkbench()));
    await tester.pumpAndSettle();

    // The bundled file is what opens first.
    expect(find.text('greensleeves.musicxml'), findsOneWidget);
    expect(find.textContaining('2 parts'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.library_music_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Orchestra · short'));
    await tester.pumpAndSettle();

    expect(find.text('Orchestra · short'), findsOneWidget);
    expect(find.textContaining('33 parts'), findsOneWidget);
    expect(find.textContaining('16 measures'), findsOneWidget);
    // Measured while painting and read back after the frame, so it is only
    // there once a frame has actually been drawn.
    expect(find.textContaining('engraved in'), findsOneWidget);
  });
}
