import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songbird_music_notation/songbird_music_notation.dart';
import 'package:songbird_music_notation/src/layout/score_pages.dart';
import 'package:songbird_music_notation/src/painting/opentype_outlines.dart';
import 'package:songbird_score/demo.dart';
import 'package:songbird_score/songbird_score.dart';
import 'package:songbird_smufl/songbird_smufl.dart';

import 'support/showcase.dart';
import 'support/snippet.dart';

/// Where the files are written when SONGBIRD_RENDER_DIR is set, to be looked
/// at in a reader.
void _keep(String name, Uint8List bytes) {
  final directory = Platform.environment['SONGBIRD_RENDER_DIR'];
  if (directory == null) return;
  File('$directory/$name').writeAsBytesSync(bytes);
}

/// What is in the streams of [pdf], uncompressed, and its other objects.
String _contentsOf(Uint8List pdf) {
  final text = latin1.decode(pdf);
  final contents = StringBuffer();
  for (final object in RegExp(
    r'\d+ 0 obj\n(.*?)\nendobj\n',
    dotAll: true,
  ).allMatches(text)) {
    final body = object[1]!;
    final at = body.indexOf('\nstream\n');
    if (at < 0) {
      contents.writeln(body);
      continue;
    }
    contents.writeln(body.substring(0, at));
    // Pictures and the font are not read as text.
    if (body.contains('/Subtype')) continue;
    contents.writeln(
      latin1.decode(
        zlib.decode(
          latin1.encode(
            body.substring(at + 8, body.length - '\nendstream'.length),
          ),
        ),
      ),
    );
  }
  return contents.toString();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadShowcase);

  ScorePages pagesOf(
    Score score, {
    PaperSize paper = PaperSize.a4,
    double staffHeight = 7,
    EngravingStyle? style,
  }) => ScorePages.layOut(
    score: score,
    engine: LayoutEngine(font: font, style: style),
    paper: paper,
    staffHeight: staffHeight,
  );

  group('the pages of a score', () {
    test('hold every system once, in order, within the margins', () {
      final score = buildOrchestralScore(measures: 24);
      final sheets = pagesOf(score);
      expect(sheets.pages.length, greaterThan(1));
      expect(
        [
          for (final page in sheets.pages)
            for (final system in page.systems)
              for (final measure in system.measures) measure.index,
        ],
        [for (var i = 0; i < score.measureCount; i++) i],
      );
      final margin = const EngravingStyle().pageMargin;
      for (final page in sheets.pages) {
        expect(
          page.size.height * sheets.staffSpace,
          closeTo(PaperSize.a4.height, 0.01),
        );
        expect(page.systems, isNotEmpty);
        for (final system in page.systems) {
          expect(
            system.top - system.staves.first.contentTop,
            greaterThan(margin - 0.01),
          );
          expect(
            system.top + system.height,
            lessThan(page.size.height - margin + 0.01),
          );
        }
      }
    });

    test('have staves of the height asked for, or less where a system '
        'is higher than the paper', () {
      expect(pagesOf(buildShowcaseScore()).staffSpace, 7 / 4);
      expect(
        pagesOf(buildOrchestralScore(measures: 4)).staffSpace,
        lessThan(7 / 4),
      );
    });

    test('have the title on the first alone', () {
      final pages = pagesOf(buildShowcaseScore(), staffHeight: 10).pages;
      expect(pages.length, greaterThan(1));
      expect(pages.first.headerElements, isNotEmpty);
      expect(pages.first.systems, isNotEmpty);
      for (final page in pages.skip(1)) {
        expect(page.headerElements, isEmpty);
      }
    });

    test('begin where the score asks for a new page', () {
      final score = scoreOfMeasures('''
<measure number="1">${attributesXml()}$restMeasureXml</measure>
<measure number="2"><print new-page="yes"/>$restMeasureXml</measure>
''');
      expect(pagesOf(score).pages, hasLength(2));
      expect(
        pagesOf(
          score,
          style: const EngravingStyle(honourSystemBreaks: false),
        ).pages,
        hasLength(1),
      );
    });

    test('are one, with nothing on it, for a score without parts', () {
      final pages = pagesOf(Score()).pages;
      expect(pages.single.systems, isEmpty);
    });
  });

  group('the outlines of a font', () {
    late OpenTypeOutlines outlines;
    late int length;

    setUpAll(() async {
      final data = await rootBundle.load(SmuflFont.bravuraFontAsset);
      outlines = OpenTypeOutlines.parse(data)!;
      length = outlines.cffWithOnly({}).length;
    });

    test('are found for the signs of the music', () {
      final clef = outlines.glyphOf(SmuflGlyphs.gClef.text.runes.single);
      expect(clef, isNotNull);
      expect(outlines.glyphOf(0x10FFFF), isNull);
      expect(outlines.unitsPerEm, 1000);
    });

    test('are emptied for the signs that are not used', () {
      final clef = outlines.glyphOf(SmuflGlyphs.gClef.text.runes.single)!;
      final one = outlines.cffWithOnly({clef});
      expect(one, hasLength(length));
      expect(zlib.encode(one).length, lessThan(length ~/ 8));
      expect(one, isNot(outlines.cffWithOnly({})));
    });

    test('are not read from what is not such a font', () {
      expect(OpenTypeOutlines.parse(ByteData(0)), isNull);
      expect(OpenTypeOutlines.parse(ByteData(64)), isNull);
      final cutShort = ByteData(16)..setUint32(0, 0x4F54544F);
      cutShort.setUint16(4, 9);
      expect(OpenTypeOutlines.parse(cutShort), isNull);
    });
  });

  group('a PDF', () {
    test('of the showcase has its pages, its font and its title', () async {
      final pdf = await renderScoreToPdf(
        score: buildShowcaseScore(),
        font: font,
      );
      _keep('showcase.pdf', pdf);
      final text = latin1.decode(pdf);
      expect(text, startsWith('%PDF-1.7'));
      expect(text, endsWith('%%EOF\n'));
      // A4 in points.
      expect(text, contains('/MediaBox [0 0 595.2756 841.8898]'));
      expect(text, contains('/FontFile3'));
      expect(text, contains('/Title <FEFF004100200050'));
      expect(pdf.length, lessThan(500000));
    });

    test('has each object where its table says it is', () async {
      final pdf = await renderScoreToPdf(
        score: buildShowcaseScore(),
        font: font,
      );
      final text = latin1.decode(pdf);
      final table = int.parse(
        RegExp(r'startxref\n(\d+)\n').firstMatch(text)![1]!,
      );
      expect(text.substring(table), startsWith('xref\n'));
      final entries = RegExp(
        r'(\d{10}) 00000 n ',
      ).allMatches(text.substring(table)).toList();
      expect(entries, isNotEmpty);
      for (final (index, entry) in entries.indexed) {
        expect(
          text.substring(int.parse(entry[1]!)),
          startsWith('${index + 1} 0 obj\n'),
        );
      }
    });

    test('of the longest system there is stays on its paper', () async {
      final pdf = await renderScoreToPdf(
        score: buildOrchestralScore(measures: 8),
        font: font,
        paper: PaperSize.a3.turned,
      );
      _keep('orchestra.pdf', pdf);
      expect(latin1.decode(pdf), contains('/MediaBox [0 0 1190.5512'));
    });

    test('draws its signs as pictures without a font to take in', () async {
      final pdf = await renderScoreToPdf(
        score: buildShowcaseScore(),
        font: font,
        musicFontData: ByteData(0),
      );
      _keep('showcase_pictures.pdf', pdf);
      final contents = _contentsOf(pdf);
      expect(contents, isNot(contains('/FontFile3')));
      expect(contents, isNot(contains(' Tj')));
      expect(contents, contains('/Words1 Do'));
    });

    test('has the background of its palette, and none on white', () async {
      final score = scoreOfMeasures(
        '<measure number="1">${attributesXml()}$restMeasureXml</measure>',
      );
      final onWhite = _contentsOf(
        await renderScoreToPdf(score: score, font: font),
      );
      final onRed = _contentsOf(
        await renderScoreToPdf(
          score: score,
          font: font,
          style: const EngravingStyle(
            colors: NotationColors(background: Color(0xFFFF0000)),
          ),
        ),
      );
      expect(onWhite, isNot(contains('1 0 0 rg')));
      expect(onRed, contains('1 0 0 rg'));
    });

    test('refuses a staff of no height', () {
      expect(
        () => renderScoreToPdf(score: Score(), font: font, staffHeight: 0),
        throwsArgumentError,
      );
    });
  });

  test('a PNG is a picture of the whole layout', () async {
    final layout = LayoutEngine(
      font: font,
    ).layout(buildShowcaseScore(), width: 120);
    final png = await renderScoreToPng(
      layout: layout,
      font: font,
      style: EngravingStyle.fromFont(font),
      staffSpace: 8,
    );
    final codec = await ui.instantiateImageCodec(png);
    final image = (await codec.getNextFrame()).image;
    expect(image.width, 960);
    expect(image.height, (layout.size.height * 8).ceil());
    expect(math.max(image.width, image.height), lessThan(16000));
  });
}
