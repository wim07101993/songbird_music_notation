import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:songbird_music_notation/src/layout/engraving_style.dart';
import 'package:songbird_music_notation/src/layout/layout_elements.dart';
import 'package:songbird_music_notation/src/layout/layout_engine.dart';
import 'package:songbird_music_notation/src/layout/paper_size.dart';
import 'package:songbird_music_notation/src/layout/score_layout.dart';
import 'package:songbird_music_notation/src/layout/score_pages.dart';
import 'package:songbird_music_notation/src/painting/curve_dashes.dart';
import 'package:songbird_music_notation/src/painting/opentype_outlines.dart';
import 'package:songbird_music_notation/src/painting/pdf_file.dart';
import 'package:songbird_music_notation/src/painting/score_painter.dart';
import 'package:songbird_music_notation/src/painting/text_styles.dart';
import 'package:songbird_score/songbird_score.dart';
import 'package:songbird_smufl/songbird_smufl.dart';

/// Engraves [score] on sheets of [paper] and gives the bytes of a PDF file.
///
/// The staves are [staffHeight] millimetres high, or as much less as it takes
/// to have the highest system fit on a sheet. A system begins a new page where
/// the score asks for one, unless [EngravingStyle.honourSystemBreaks] is off.
/// The colours are those of [style], the background included: give it a
/// palette for paper if the one on screen is not.
///
/// The music is drawn as outlines, sharp at any size, with the signs of the
/// music font that the score uses put into the file. For that the font file
/// is needed, which is [musicFontData]; for the bundled Bravura it is loaded
/// when it is not given. Words are drawn as pictures at 600 dots to the inch,
/// since Flutter does not hand out the files of the fonts it sets them in:
/// they look as they do on screen, and cannot be searched or copied. Without
/// a font file with PostScript outlines the signs are drawn that way as well.
Future<Uint8List> renderScoreToPdf({
  required Score score,
  required SmuflFont font,
  EngravingStyle? style,
  PaperSize paper = PaperSize.a4,
  double staffHeight = 7,
  ByteData? musicFontData,
}) async {
  final engine = LayoutEngine(font: font, style: style);
  final pages = ScorePages.layOut(
    score: score,
    engine: engine,
    paper: paper,
    staffHeight: staffHeight,
  );
  final fontData = musicFontData ?? await _bundledFontData(font);
  final writer = _ScorePdfWriter(
    font: font,
    style: engine.style,
    outlines: fontData == null ? null : OpenTypeOutlines.parse(fontData),
    pointsPerSpace: pages.staffSpace * _pointsPerMillimetre,
  );
  for (final page in pages.pages) {
    await writer.addPage(page);
  }
  return writer.finish(title: score.metadata.title);
}

const double _pointsPerMillimetre = 72 / 25.4;

Future<ByteData?> _bundledFontData(SmuflFont font) async {
  if (font.family != SmuflFont.bravuraFallback.family ||
      font.package != SmuflFont.bravuraFallback.package) {
    return null;
  }
  try {
    return await rootBundle.load(SmuflFont.bravuraFontAsset);
  } on Object {
    // Without an asset bundle, or in an app that leaves the font out.
    return null;
  }
}

/// Words as a picture: a mask through which one colour is printed.
class _TextPicture {
  _TextPicture({
    required this.name,
    required this.bounds,
    required this.textSize,
  });

  /// What the pages call it.
  final String name;

  /// Where the picture is from the beginning of the baseline, in staff
  /// spaces.
  final Rect bounds;

  /// The size of the text itself, without the room left round it.
  final Size textSize;
}

class _ScorePdfWriter {
  _ScorePdfWriter({
    required this.font,
    required this.style,
    required this.outlines,
    required this.pointsPerSpace,
  });

  final SmuflFont font;
  final EngravingStyle style;
  final OpenTypeOutlines? outlines;
  final double pointsPerSpace;

  static const double _dotsPerInch = 600;

  final PdfFile _file = PdfFile();
  late final int _pageTree = _file.reserve();

  /// Shared by all the pages, and defined once everything they use is known.
  late final int _resources = _file.reserve();

  final List<int> _pages = [];
  final Set<int> _usedGlyphs = {};
  final Map<(String, TextStyle), _TextPicture?> _pictures = {};
  final List<String> _pictureEntries = [];
  StringBuffer _out = StringBuffer();

  /// Colours are worked out in one place, for the screen and for paper.
  late ScorePainter _colourOf;

  Future<void> addPage(ScoreLayout page) async {
    _colourOf = ScorePainter(
      layout: page,
      font: font,
      style: style,
      staffSpace: 1,
    );
    _out = StringBuffer();
    final height = page.size.height * pointsPerSpace;
    // From here on everything is in staff spaces with y downwards, as it is
    // in the layout.
    _write([pointsPerSpace, 0, 0, -pointsPerSpace, 0, height], 'cm');
    // The limit Flutter has, so that a sharp corner is cut off alike.
    _write([4], 'M');
    final background = style.colors.background;
    if (background != const Color(0xFFFFFFFF)) {
      _fillColour(background);
      _rectangle(Offset.zero & page.size);
      _out.writeln('f');
    }

    for (final element in page.headerElements) {
      await _draw(element, Offset.zero);
    }
    for (final system in page.systems) {
      for (final element in system.elements) {
        await _draw(element, Offset(system.left, system.top));
      }
      for (final staff in system.staves) {
        for (final element in staff.elements) {
          await _draw(element, Offset(system.left, staff.pageTop));
        }
      }
    }

    final content = _file.addStream(latin1.encode(_out.toString()));
    final width = page.size.width * pointsPerSpace;
    _pages.add(
      _file.add(
        '<< /Type /Page /Parent $_pageTree 0 R '
        '/MediaBox [0 0 ${PdfFile.number(width)} ${PdfFile.number(height)}] '
        '/Resources $_resources 0 R /Contents $content 0 R >>',
      ),
    );
  }

  Uint8List finish({String? title}) {
    final music = _addMusicFont();
    _file
      ..define(
        _resources,
        '<< /Font << ${music == null ? '' : '/Music $music 0 R'} >> '
        '/XObject << ${_pictureEntries.join(' ')} >> >>',
      )
      ..define(
        _pageTree,
        '<< /Type /Pages /Count ${_pages.length} '
        '/Kids [${_pages.map((page) => '$page 0 R').join(' ')}] >>',
      );
    final catalog = _file.add('<< /Type /Catalog /Pages $_pageTree 0 R >>');
    final info = _file.add(
      '<< /Producer (songbird_music_notation) '
      '${title == null ? '' : '/Title ${PdfFile.textString(title)}'} >>',
    );
    return _file.write(catalog: catalog, info: info);
  }

  int? _addMusicFont() {
    final outlines = this.outlines;
    if (outlines == null || _usedGlyphs.isEmpty) return null;
    // The six letters say that this is a part of the font and not all of it.
    final name = 'SONGBD+${font.family.replaceAll(RegExp('[^A-Za-z0-9]'), '')}';
    final program = _file.addStream(
      outlines.cffWithOnly(_usedGlyphs),
      entries: '/Subtype /CIDFontType0C',
    );
    final box = [
      for (final edge in outlines.boundingBox)
        PdfFile.number(edge * 1000 / outlines.unitsPerEm),
    ];
    final descriptor = _file.add(
      '<< /Type /FontDescriptor /FontName /$name /Flags 4 '
      '/FontBBox [${box.join(' ')}] /ItalicAngle 0 /Ascent ${box[3]} '
      '/Descent ${box[1]} /CapHeight ${box[3]} /StemV 80 '
      '/FontFile3 $program 0 R >>',
    );
    final descendant = _file.add(
      '<< /Type /Font /Subtype /CIDFontType0 /BaseFont /$name '
      '/CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) '
      '/Supplement 0 >> /FontDescriptor $descriptor 0 R >>',
    );
    return _file.add(
      '<< /Type /Font /Subtype /Type0 /BaseFont /$name '
      '/Encoding /Identity-H /DescendantFonts [$descendant 0 R] >>',
    );
  }

  Future<void> _draw(LayoutElement element, Offset origin) async {
    final colour = _colourOf.inkFor(element);
    switch (element) {
      case GlyphElement():
        await _drawGlyph(element, origin, colour);
      case LineElement():
        _drawLine(element, origin, colour);
      case BeamElement():
        _fillColour(colour);
        _polygon(element.corners, origin);
        _out.writeln('h f');
      case CurveElement():
        _drawCurve(element, origin, colour);
      case TextElement():
        await _drawText(element, origin, colour);
      case PolygonElement():
        _drawPolygon(element, origin, colour);
      case RectElement():
        _drawRect(element, origin, colour);
    }
  }

  Future<void> _drawGlyph(
    GlyphElement element,
    Offset origin,
    Color colour,
  ) async {
    final text = element.glyph.text;
    if (text.isEmpty) return;
    final at = element.origin + origin;
    final cos = math.cos(element.rotation);
    final sin = math.sin(element.rotation);
    final numbers = [
      for (final character in text.runes) outlines?.glyphOf(character),
    ];
    if (numbers.length == 1 && numbers.single != null) {
      final number = numbers.single!;
      _usedGlyphs.add(number);
      _fillColour(colour);
      _out.writeln('BT');
      _write([SmuflFont.fontSizeForStaffSpace(1)], 'Tf', name: 'Music');
      // Letters stand upwards and the page here runs downwards, so the
      // second column is turned over.
      _write([
        cos * element.scale,
        sin * element.scale,
        sin * element.scaleY,
        -cos * element.scaleY,
        at.dx,
        at.dy,
      ], 'Tm');
      _out.writeln('<${number.toRadixString(16).padLeft(4, '0')}> Tj ET');
      return;
    }
    final picture = await _pictureOf(
      text,
      musicTextStyle(font, color: colour, staffSpace: _dotsPerSpace),
    );
    if (picture == null) return;
    _out.writeln('q');
    _write([
      cos * element.scale,
      sin * element.scale,
      -sin * element.scaleY,
      cos * element.scaleY,
      at.dx,
      at.dy,
    ], 'cm');
    _placePicture(picture, Offset.zero);
    _out.writeln('Q');
  }

  void _drawLine(LineElement element, Offset origin, Color colour) {
    _strokeColour(colour);
    _write([element.thickness], 'w');
    final dash = element.dashLength;
    if (dash != null) _dashes(dash, element.gapLength ?? dash);
    _move(element.from + origin);
    _line(element.to + origin);
    _out.writeln('S');
    if (dash != null) _out.writeln('[] 0 d');
  }

  void _drawCurve(CurveElement element, Offset origin, Color colour) {
    final start = element.start + origin;
    final end = element.end + origin;
    final c1 = element.control1 + origin;
    final c2 = element.control2 + origin;
    final bulge = (c1.dy - start.dy).sign * element.thickness;

    if (element.lineStyle != LineStyle.solid) {
      final up = Offset(0, -bulge / 2);
      final m1 = c1 + up;
      final m2 = c2 + up;
      final length =
          (Path()
                ..moveTo(start.dx, start.dy)
                ..cubicTo(m1.dx, m1.dy, m2.dx, m2.dy, end.dx, end.dy))
              .computeMetrics()
              .fold(0.0, (length, metric) => length + metric.length);
      if (length <= 0) return;
      final dotted = element.lineStyle == LineStyle.dotted;
      final dashes = dashesAlongCurve(length, dotted: dotted);
      final weight = (element.thickness + element.endThickness) / 2;
      _strokeColour(colour);
      // A dash of no length with round ends is a dot, as wide as the line.
      _write([if (dotted) weight * 1.5 else weight], 'w');
      _out.writeln('1 J');
      // A hair less than the white that was worked out, so that the last
      // stroke is not lost to the rounding of the length.
      _dashes(dashes.dash, dashes.step - dashes.dash - 0.001);
      _move(start);
      _curve(m1, m2, end);
      _out.writeln('S [] 0 d 0 J');
      return;
    }

    _fillColour(colour);
    _strokeColour(colour);
    // The tapered ends would otherwise vanish at small sizes.
    _write([element.endThickness], 'w');
    _move(start);
    _curve(c1, c2, end);
    final back = Offset(0, -bulge);
    _curve(c2 + back, c1 + back, start);
    _out.writeln('h B');
  }

  Future<void> _drawText(
    TextElement element,
    Offset origin,
    Color colour,
  ) async {
    final picture = await _pictureOf(
      element.text,
      wordsTextStyle(
        element,
        fonts: style.fonts,
        color: colour,
        staffSpace: _dotsPerSpace,
      ),
    );
    if (picture == null) return;
    final at = element.origin + origin;
    final width = picture.textSize.width;
    final left = switch (element.alignment) {
      TextAlignment.left => at.dx,
      TextAlignment.center => at.dx - width / 2,
      TextAlignment.right => at.dx - width,
    };
    // The line of a string is broken to let a fret number through.
    if (element.role == ElementRole.tabNumber) {
      _fillColour(style.colors.background);
      _rectangle(
        Rect.fromLTWH(
          left - 0.12,
          at.dy + picture.bounds.top + _roomRound,
          width + 0.24,
          picture.textSize.height,
        ),
      );
      _out.writeln('f');
    }
    _placePicture(picture, Offset(left, at.dy));
  }

  void _drawPolygon(PolygonElement element, Offset origin, Color colour) {
    if (element.points.isEmpty) return;
    if (element.filled) {
      _fillColour(colour);
    } else {
      _strokeColour(colour);
      _write([element.thickness], 'w');
    }
    _polygon(element.points, origin);
    if (element.closed) _out.writeln('h');
    _out.writeln(element.filled ? 'f' : 'S');
  }

  void _drawRect(RectElement element, Offset origin, Color colour) {
    if (element.filled) {
      _fillColour(colour);
    } else {
      _strokeColour(colour);
      _write([element.thickness], 'w');
    }
    final rect = element.rect.shift(origin);
    final radius = math.min(element.cornerRadius, rect.shortestSide / 2);
    if (radius > 0) {
      // How far along the tangent a cubic is pulled to look like a quarter of
      // a circle.
      final pull = radius * (1 - 0.5523);
      final Rect(:left, :top, :right, :bottom) = rect;
      _move(Offset(left + radius, top));
      _line(Offset(right - radius, top));
      _curve(
        Offset(right - pull, top),
        Offset(right, top + pull),
        Offset(right, top + radius),
      );
      _line(Offset(right, bottom - radius));
      _curve(
        Offset(right, bottom - pull),
        Offset(right - pull, bottom),
        Offset(right - radius, bottom),
      );
      _line(Offset(left + radius, bottom));
      _curve(
        Offset(left + pull, bottom),
        Offset(left, bottom - pull),
        Offset(left, bottom - radius),
      );
      _line(Offset(left, top + radius));
      _curve(
        Offset(left, top + pull),
        Offset(left + pull, top),
        Offset(left + radius, top),
      );
      _out.writeln('h');
    } else {
      _rectangle(rect);
    }
    _out.writeln(element.filled ? 'f' : 'S');
  }

  // -------------------------------------------------------------- pictures

  double get _dotsPerSpace => pointsPerSpace * _dotsPerInch / 72;

  /// The room left round words, in staff spaces: an italic letter leans out
  /// of the box its text is measured by.
  static const double _roomRound = 0.5;

  /// The picture of [text] set in [textStyle], which is sized in dots. Made
  /// once for all the places it is printed at; null when it shows nothing.
  Future<_TextPicture?> _pictureOf(String text, TextStyle textStyle) async {
    final key = (text, textStyle);
    if (_pictures.containsKey(key)) return _pictures[key];
    return _pictures[key] = await _makePicture(text, textStyle);
  }

  Future<_TextPicture?> _makePicture(String text, TextStyle textStyle) async {
    if (text.trim().isEmpty) return null;
    final painter = TextPainter(
      // Only how much of each dot the letters cover is looked at.
      text: TextSpan(
        text: text,
        style: textStyle.copyWith(color: const Color(0xFF000000)),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final room = (_roomRound * _dotsPerSpace).ceil();
    final width = painter.width.ceil() + 2 * room;
    final height = painter.height.ceil() + 2 * room;
    final baseline = painter.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    final recorder = ui.PictureRecorder();
    painter.paint(
      Canvas(recorder),
      Offset(room.toDouble(), room.toDouble()),
    );
    final textSize = painter.size / _dotsPerSpace;
    painter.dispose();
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    picture.dispose();
    final data = await image.toByteData();
    image.dispose();
    if (data == null) {
      throw StateError('The words "$text" could not be drawn.');
    }

    final mask = Uint8List(width * height);
    for (var i = 0; i < mask.length; i++) {
      mask[i] = data.getUint8(4 * i + 3);
    }
    final maskNumber = _file.addStream(
      mask,
      entries:
          '/Type /XObject /Subtype /Image /Width $width /Height $height '
          '/ColorSpace /DeviceGray /BitsPerComponent 8',
    );
    final (red, green, blue) = _bytesOf(textStyle.color!);
    // One dot of the colour, stretched over the whole of the mask.
    final number = _file.addStream(
      [red, green, blue],
      entries:
          '/Type /XObject /Subtype /Image /Width 1 /Height 1 '
          '/ColorSpace /DeviceRGB /BitsPerComponent 8 /SMask $maskNumber 0 R',
    );
    final name = 'Words${_pictureEntries.length + 1}';
    _pictureEntries.add('/$name $number 0 R');
    return _TextPicture(
      name: name,
      bounds: Rect.fromLTWH(
        -room / _dotsPerSpace,
        -(baseline + room) / _dotsPerSpace,
        width / _dotsPerSpace,
        height / _dotsPerSpace,
      ),
      textSize: textSize,
    );
  }

  void _placePicture(_TextPicture picture, Offset baselineStart) {
    final box = picture.bounds.shift(baselineStart);
    _out.writeln('q');
    _write([box.width, 0, 0, -box.height, box.left, box.bottom], 'cm');
    _out.writeln('/${picture.name} Do Q');
  }

  // ------------------------------------------------------------- operators

  void _write(List<double> operands, String operator, {String? name}) {
    if (name != null) _out.write('/$name ');
    for (final operand in operands) {
      _out
        ..write(PdfFile.number(operand))
        ..write(' ');
    }
    _out.writeln(operator);
  }

  void _move(Offset to) => _write([to.dx, to.dy], 'm');

  void _line(Offset to) => _write([to.dx, to.dy], 'l');

  void _curve(Offset c1, Offset c2, Offset to) =>
      _write([c1.dx, c1.dy, c2.dx, c2.dy, to.dx, to.dy], 'c');

  void _rectangle(Rect rect) =>
      _write([rect.left, rect.top, rect.width, rect.height], 're');

  void _polygon(List<Offset> points, Offset origin) {
    _move(points.first + origin);
    for (final point in points.skip(1)) {
      _line(point + origin);
    }
  }

  void _dashes(double dash, double gap) => _out.writeln(
    '[${PdfFile.number(dash)} ${PdfFile.number(math.max(gap, 0.01))}] 0 d',
  );

  void _fillColour(Color colour) => _write(_componentsOf(colour), 'rg');

  void _strokeColour(Color colour) => _write(_componentsOf(colour), 'RG');

  /// [colour] as it looks on the background, for the ones that let it through.
  Color _onBackground(Color colour) => colour.a >= 1
      ? colour
      : Color.alphaBlend(colour, style.colors.background);

  List<double> _componentsOf(Color colour) {
    final opaque = _onBackground(colour);
    return [opaque.r, opaque.g, opaque.b];
  }

  (int, int, int) _bytesOf(Color colour) {
    final value = _onBackground(colour).toARGB32();
    return (value >> 16 & 0xFF, value >> 8 & 0xFF, value & 0xFF);
  }
}
