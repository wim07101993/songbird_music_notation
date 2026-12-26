import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songbird_music_notation/songbird_music_notation.dart';
import 'package:songbird_music_notation/src/layout/multi_measure_rests.dart';
import 'package:songbird_musicxml/songbird_musicxml.dart';
import 'package:songbird_score/demo.dart';
import 'package:songbird_score/songbird_score.dart';
import 'package:songbird_smufl/songbird_smufl.dart';

/// What holds for any score at any width, whatever is in it.
///
/// Checked on the two scores built in code and, where they have been
/// fetched, on the MusicXML sample set, which is where the music is that
/// nobody thought of.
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

  final scores = <String, Score Function()>{
    'the showcase': buildShowcaseScore,
    'the orchestral demo': () => buildOrchestralScore(measures: 12),
    for (final file in _sampleFiles())
      file.uri.pathSegments.last: () => const MusicXmlReader()
          .readDocument(MusicXmlDocument.fromBytes(file.readAsBytesSync()))
          .score,
  };

  /// Everything [layout] draws, in the order it draws it and with where it
  /// stands on the page.
  List<String> drawnBy(ScoreLayout layout) => [
    for (final system in layout.systems) ...[
      'system at ${system.top}',
      for (final element in system.elements)
        '${element.runtimeType} ${element.role.name} ${element.bounds}',
      for (final staff in system.staves) ...[
        'staff at ${staff.pageTop}',
        for (final element in staff.elements)
          '${element.runtimeType} ${element.role.name} ${element.bounds}',
      ],
    ],
  ];

  for (final MapEntry(key: name, value: build) in scores.entries) {
    group(name, () {
      late Score score;
      late ScoreLayout layout;

      setUpAll(() {
        score = build();
        layout = LayoutEngine(font: font).layout(score, width: 120);
      });

      test('is engraved the same way twice', () {
        expect(
          drawnBy(LayoutEngine(font: font).layout(score, width: 120)),
          drawnBy(layout),
        );
      });

      test('has nothing drawn past the end of its staves', () {
        for (final system in layout.systems) {
          // Where the lines of the staves stop: the margin of the page, or
          // further out for a measure too long to fit on it.
          final lines = [
            for (final staff in system.staves)
              for (final element in staff.elements)
                if (element.role == ElementRole.staffLine) element.bounds,
          ].reduce((a, b) => a.expandToInclude(b));
          final end = lines.right;
          for (final staff in system.staves) {
            for (final element in staff.elements) {
              // Words longer than the staff itself have nowhere to go: they
              // are not broken over two lines.
              if (element.bounds.width > lines.width) continue;
              expect(
                element.bounds.right,
                lessThanOrEqualTo(end + 0.5),
                reason:
                    '${element.role.name} of ${element.source} in system '
                    '${system.index + 1} ends ${element.bounds.right - end} '
                    'past the staff',
              );
            }
          }
        }
      });

      test('has every note and rest it prints drawn', () {
        final drawn = Set<Object>.identity();
        for (final system in layout.systems) {
          for (final staff in system.staves) {
            for (final element in staff.elements) {
              final owner = element.owner;
              final source = element.source;
              if (owner != null) drawn.add(owner);
              if (source != null) drawn.add(source);
            }
          }
        }
        final hidden = MultiMeasureRests(score);
        for (final part in score.parts) {
          for (final (index, measure) in part.measures.indexed) {
            // A measure under the long rest of the one before it is not
            // printed at all.
            if (hidden.hides(index) || hidden.lengthAt(index) != null) continue;
            for (final event in measure.events) {
              final printed = switch (event) {
                final Chord chord =>
                  chord.isPrinted &&
                      chord.notes.any((note) => note.printObject),
                final Rest rest => rest.printObject,
                _ => false,
              };
              if (!printed) continue;
              expect(
                drawn.contains(event),
                isTrue,
                reason:
                    '$event at ${event.position} in measure ${measure.number} '
                    'of ${part.name} is not drawn',
              );
            }
          }
        }
      });
    });
  }
}

/// The fetched MusicXML samples, or none if they have not been fetched.
List<File> _sampleFiles() {
  for (final path in const ['samples', '../../samples']) {
    final directory = Directory(path);
    if (!directory.existsSync()) continue;
    return directory
        .listSync()
        .whereType<File>()
        .where(
          (file) =>
              file.path.endsWith('.musicxml') || file.path.endsWith('.xml'),
        )
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
  }
  return const [];
}
