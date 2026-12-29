import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songbird_music_notation/songbird_music_notation.dart';
import 'package:songbird_score/songbird_score.dart';
import 'package:songbird_smufl/songbird_smufl.dart';

/// Where the ink actually lands.
///
/// Everything else asks the layout where it put things. This paints a page and
/// reads the pixels back, because the two can disagree: the layout was right
/// about a scaled glyph and the painter drew it half a staff space lower, and
/// nothing that only asked the layout could have noticed.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SmuflFont font;
  late NotationMetrics metrics;
  late EngravingStyle style;

  setUpAll(() async {
    final bytes = await rootBundle.load(
      'packages/songbird_smufl/assets/fonts/Bravura.otf',
    );
    await (FontLoader(
      'packages/songbird_smufl/Bravura',
    )..addFont(Future.value(bytes))).load();
    font = await loadBravura();
    metrics = NotationMetrics(font: font);
    style = EngravingStyle.fromFont(font);
  });

  test('the paper reaches the edges of a picture that ends between two '
      'pixels', () async {
    final image = await renderScoreToImage(
      layout: ScoreLayout(
        score: Score(),
        systems: const [],
        headerElements: const [],
        size: const Size(10.04, 8.04),
        staffSpace: 1,
      ),
      font: font,
      style: style,
      staffSpace: 10,
    );
    expect((image.width, image.height), (101, 81));
    final pixels = (await image.toByteData())!.buffer.asUint8List();
    expect(pixels, everyElement(255));
  });

  /// Paints [elements] on their own and returns the rows that carry ink,
  /// in staff spaces.
  Future<({double top, double bottom})> inkOf(
    List<LayoutElement> elements, {
    double staffSpace = 60,
  }) async {
    const size = Size(10, 8);
    final image = await renderScoreToImage(
      layout: ScoreLayout(
        score: Score(),
        systems: const [],
        headerElements: elements,
        size: size,
        staffSpace: 1,
      ),
      font: font,
      style: style,
      staffSpace: staffSpace,
    );
    final data = await image.toByteData();
    final pixels = data!.buffer.asUint8List();
    final width = image.width;
    var top = -1;
    var bottom = -1;
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < width; x++) {
        // Anything appreciably darker than the paper.
        if (pixels[(y * width + x) * 4] < 128) {
          if (top < 0) top = y;
          bottom = y;
          break;
        }
      }
    }
    expect(top, isNonNegative, reason: 'nothing was drawn');
    return (top: top / staffSpace, bottom: (bottom + 1) / staffSpace);
  }

  /// A glyph drawn at [scale] with its own origin asked for at y = 3.
  Future<({double top, double bottom})> glyphInk(
    SmuflGlyph glyph,
    double scale,
  ) => inkOf([
    GlyphElement(
      glyph: glyph,
      origin: const Offset(1, 3),
      role: ElementRole.notehead,
      scale: scale,
      size: metrics.glyphSize(glyph) * scale,
      aboveOrigin: metrics.glyphTop(glyph) * scale,
    ),
  ]);

  test('a glyph is drawn from the baseline the layout gave it', () async {
    const glyph = NotationGlyphs.repeatDots;
    final ink = await glyphInk(glyph, 1);
    expect(ink.top, closeTo(3 - metrics.glyphTop(glyph), 0.05));
    expect(ink.bottom, closeTo(3 - metrics.glyphBottom(glyph), 0.05));
  });

  test('and from the same place when it is drawn smaller', () async {
    // The bug this is here for: everything is measured in staff spaces and the
    // canvas carries the zoom, so a glyph at its natural size was laid out
    // four logical pixels tall. Text is snapped to whole logical pixels, and
    // half a logical pixel is half a staff space — so a mark at three quarters
    // came out half a space low while the same mark at full size happened to
    // land on a whole number and looked right.
    for (final scale in [0.75, 0.6, 0.5]) {
      const glyph = NotationGlyphs.repeatDots;
      final ink = await glyphInk(glyph, scale);
      expect(
        ink.top,
        closeTo(3 - metrics.glyphTop(glyph) * scale, 0.05),
        reason: 'at $scale',
      );
      expect(
        ink.bottom,
        closeTo(3 - metrics.glyphBottom(glyph) * scale, 0.05),
        reason: 'at $scale',
      );
    }
  });

  test('a word stands where the layout put it, at any size', () async {
    // The test runner ships no text font, so how far a letter reaches below
    // its baseline is not something to assert against. What can be asserted is
    // that the same word given the same baseline lands in the same place
    // however large it is set — which is what the rounding broke.
    double? reach;
    for (final fontSize in [1.2, 1.8, 2.4, 3.7]) {
      final ink = await inkOf([
        TextElement(
          text: '88',
          origin: const Offset(1, 3),
          fontSize: fontSize,
          role: ElementRole.text,
          measuredWidth: 2,
        ),
      ]);
      // The descent grows with the size; what must not move is the baseline
      // it grows from.
      final below = (ink.bottom - 3) / fontSize;
      reach ??= below;
      // Loose enough for the runner's stand-in box, whose own metrics
      // quantise, and far tighter than the half a staff space that was wrong.
      expect(below, closeTo(reach, 0.06), reason: 'at $fontSize');
    }
  });

  test('a tempo mark and its words stand on one line', () async {
    // Which is what a reader sees first when they do not: the note hanging
    // below the words beside it. Measured against a rule drawn on the line
    // they are both supposed to stand on, so that no font is involved.
    final beat = NotationGlyphs.metronomeNote(NoteType.quarter);
    const scale = 0.75;
    final rule = await inkOf([
      const LineElement(
        from: Offset(0, 3),
        to: Offset(9, 3),
        thickness: 0.04,
        role: ElementRole.staffLine,
      ),
    ]);
    final note = await inkOf([
      GlyphElement(
        glyph: beat,
        origin: Offset(1, 3 + metrics.glyphBottom(beat) * scale),
        role: ElementRole.text,
        scale: scale,
        size: metrics.glyphSize(beat) * scale,
        aboveOrigin: metrics.glyphTop(beat) * scale,
      ),
    ]);
    expect(note.bottom, closeTo(rule.bottom, 0.06));
  });

  test('the dot of a tempo mark is centred on the line it is given', () async {
    // It is given the height of the notehead it follows. The dot cut for a
    // note in the staff would do as well, were it not that the font draws
    // the notes of a tempo mark lighter than those.
    const dot = NotationGlyphs.metronomeDot;
    for (final scale in [1.0, 0.75]) {
      final ink = await glyphInk(dot, scale);
      expect((ink.top + ink.bottom) / 2, closeTo(3, 0.05), reason: 'at $scale');
      expect(ink.bottom - ink.top, lessThan(0.6 * scale));
    }
  });

  /// Paints a curve [length] staff spaces long in [lineStyle], starting one
  /// space in, and returns the stretches of the page, from left to right,
  /// that carry its ink.
  Future<List<({double left, double right})>> inkedStretchesOf(
    LineStyle lineStyle, {
    required double length,
  }) async {
    const staffSpace = 60.0;
    final image = await renderScoreToImage(
      layout: ScoreLayout(
        score: Score(),
        systems: const [],
        headerElements: [
          CurveElement(
            start: const Offset(1, 4),
            end: Offset(1 + length, 4),
            control1: Offset(1 + length / 4, 4 - length * 0.15),
            control2: Offset(1 + length * 3 / 4, 4 - length * 0.15),
            thickness: 0.22,
            endThickness: 0.1,
            lineStyle: lineStyle,
            role: ElementRole.slur,
          ),
        ],
        size: Size(2 + length, 8),
        staffSpace: 1,
      ),
      font: font,
      style: style,
      staffSpace: staffSpace,
    );
    final data = await image.toByteData();
    final pixels = data!.buffer.asUint8List();
    final stretches = <({double left, double right})>[];
    int? began;
    for (var x = 0; x <= image.width; x++) {
      var inked = false;
      if (x < image.width) {
        for (var y = 0; y < image.height && !inked; y++) {
          inked = pixels[(y * image.width + x) * 4] < 128;
        }
      }
      if (inked) {
        began ??= x;
      } else if (began != null) {
        stretches.add((left: began / staffSpace, right: x / staffSpace));
        began = null;
      }
    }
    return stretches;
  }

  group('a curve eight spaces long', () {
    test('is one stroke when it is solid', () async {
      final strokes = await inkedStretchesOf(LineStyle.solid, length: 8);
      expect(strokes, hasLength(1));
      expect(strokes.single.left, closeTo(1, 0.1));
      expect(strokes.single.right, closeTo(9, 0.1));
    });

    test('is a row of dashes when it is dashed', () async {
      final dashes = await inkedStretchesOf(LineStyle.dashed, length: 8);
      expect(dashes.length, inInclusiveRange(5, 9));
      // It begins and ends on ink: a slur whose last dash stops short of its
      // note looks as though it has been cut off.
      expect(dashes.first.left, closeTo(1, 0.15));
      expect(dashes.last.right, closeTo(9, 0.15));
      // And the dashes are of a length, with the white between them shorter
      // than they are.
      for (var i = 1; i < dashes.length; i++) {
        final white = dashes[i].left - dashes[i - 1].right;
        expect(white, greaterThan(0.1));
        expect(white, lessThan(dashes[i].right - dashes[i].left));
      }
    });

    test('is a row of dots when it is dotted', () async {
      final dots = await inkedStretchesOf(LineStyle.dotted, length: 8);
      final dashes = await inkedStretchesOf(LineStyle.dashed, length: 8);
      expect(dots.length, greaterThan(dashes.length));
      expect(dots.first.left, closeTo(1, 0.2));
      expect(dots.last.right, closeTo(9, 0.2));
      for (final dot in dots) {
        expect(dot.right - dot.left, lessThan(0.4));
      }
    });
  });

  test('a dashed curve between two notes close together '
      'is still seen to be broken', () async {
    // The tie between two eighths, and the one between two quarters: as many
    // dashes as fit was never fewer than two whole ones, and what white that
    // left between them their round ends closed.
    for (final length in [1.4, 2.45]) {
      final dashes = await inkedStretchesOf(LineStyle.dashed, length: length);
      expect(dashes.length, greaterThan(1), reason: '$length spaces long');
      expect(dashes.first.left, closeTo(1, 0.15));
      expect(dashes.last.right, closeTo(1 + length, 0.15));
      for (var i = 1; i < dashes.length; i++) {
        expect(
          dashes[i].left - dashes[i - 1].right,
          greaterThan(0.2),
          reason: 'the white in a curve $length spaces long',
        );
      }
    }
  });

  test('what stands high over the first staff of a system is drawn '
      'when the staff itself is out of view', () async {
    // A system was looked for by its staff lines and a margin of four
    // spaces. The words over a note on its ledger lines are further up than
    // that, and were left out until the staff under them was scrolled in.
    final measure = Measure(number: '1');
    measure.attributes
      ..time = TimeSignature.simple(4, 4)
      ..clefs[1] = Clef.treble;
    measure
      ..add(
        Chord(
          position: Fraction.zero,
          rhythm: const RhythmicDuration(NoteType.whole),
          notes: [Note(pitch: Pitch.parse('C7'))],
        ),
      )
      ..add(
        Direction(
          position: Fraction.zero,
          placement: Placement.above,
          types: const [WordsDirection('dolce')],
        ),
      );
    final layout = LayoutEngine(font: font, style: style).layout(
      Score(
        parts: [Part(id: 'P1', name: 'Flute')..measures.add(measure)],
      ),
      width: 60,
    );
    final staff = layout.systems.single.staves.single;
    final words = staff.elements.whereType<TextElement>().single;
    final wordsBottom = staff.pageTop + words.bounds.bottom;
    expect(staff.pageTop - wordsBottom, greaterThan(4.5));

    const staffSpace = 10.0;
    final inView = Rect.fromLTRB(0, 0, layout.size.width, wordsBottom + 0.2);
    final recorder = PictureRecorder();
    final size = layout.size * staffSpace;
    final canvas = Canvas(recorder, Offset.zero & size);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = style.colors.background,
    );
    ScorePainter(
      layout: layout,
      font: font,
      style: style,
      staffSpace: staffSpace,
      visibleArea: () => inView,
    ).paint(canvas, size);
    final image = await recorder.endRecording().toImage(
      size.width.ceil(),
      size.height.ceil(),
    );
    final pixels = (await image.toByteData())!.buffer.asUint8List();
    var inked = 0;
    for (var y = 0; y < (inView.bottom * staffSpace).floor(); y++) {
      for (var x = 0; x < image.width; x++) {
        if (pixels[(y * image.width + x) * 4] < 128) inked++;
      }
    }
    expect(inked, greaterThan(0), reason: 'the words are in view');
  });
}
