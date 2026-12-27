import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:songbird_music_notation/songbird_music_notation.dart';
import 'package:songbird_musicxml/songbird_musicxml.dart';

/// What the example saves a score as.
enum SaveFormat {
  musicXml('MusicXML', 'musicxml', 'application/vnd.recordare.musicxml+xml'),
  pdf('PDF', 'pdf', 'application/pdf'),
  png('PNG image', 'png', 'image/png');

  const SaveFormat(
    this.label,
    this.extension,
    this.mimeType,
  );

  final String label;
  final String extension;
  final String mimeType;
}

/// The score does not fit in one picture that can still be read.
class ScoreTooLongForImage implements Exception {
  const ScoreTooLongForImage();

  @override
  String toString() =>
      'the score is too long for one image, save it as a PDF instead';
}

/// The contents of the file that saves the score of [controller] as [format].
///
/// MusicXML has the whole score. A PDF and an image are what is read: the
/// parts that are shown, engraved to the width of a sheet of A4. They are in
/// ink on white whatever the palette on screen, but keep the colours that
/// tell the voices apart.
Future<Uint8List> bytesToSave(
  ScoreController controller,
  SaveFormat format,
) async {
  if (format == SaveFormat.musicXml) {
    return utf8.encode(const MusicXmlWriter().write(controller.score));
  }
  final parts = controller.visibleParts;
  final showsAll = parts.length == controller.score.parts.length;
  final score = showsAll ? controller.score : controller.score.withParts(parts);
  final onScreen = controller.effectiveStyle;
  final style = onScreen.copyWith(
    colors: NotationColors(voices: onScreen.colors.voices),
    // The breaks are those of the full score, and leave a part read on its
    // own with lines of a measure or two.
    honourSystemBreaks: showsAll && onScreen.honourSystemBreaks,
  );
  if (format == SaveFormat.pdf) {
    return await renderScoreToPdf(
      score: score,
      font: controller.font,
      style: style,
    );
  }

  // A staff of seven millimetres on A4, as in the PDF.
  final layout = LayoutEngine(
    font: controller.font,
    style: style,
  ).layout(score, width: PaperSize.a4.width / (7 / 4));
  // 20 pixels to a staff space is about 290 to the inch. A long score gets
  // fewer, down to what can still be read.
  final staffSpace = math.min(20.0, 16000 / layout.size.longestSide);
  if (staffSpace < 8) throw const ScoreTooLongForImage();
  return await renderScoreToPng(
    layout: layout,
    font: controller.font,
    style: style,
    staffSpace: staffSpace,
  );
}
