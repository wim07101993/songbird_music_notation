import 'package:songbird_music_notation/src/layout/engraving_style.dart';
import 'package:songbird_music_notation/src/layout/font_metrics.dart';
import 'package:songbird_music_notation/src/layout/layout_elements.dart';
import 'package:songbird_score/songbird_score.dart';
import 'package:songbird_smufl/songbird_smufl.dart';

/// A lyric as it is printed under its note: its syllables, and between each
/// two that share the note the sign that runs them together.
///
/// Worked out in one place for the spacing, which gives the note room for
/// it, and for the staff, which draws it there.
class WrittenLyric {
  const WrittenLyric._(this.pieces, this.width);

  factory WrittenLyric.of(
    Lyric lyric, {
    required EngravingStyle style,
    required NotationMetrics metrics,
  }) {
    final fontSize = style.lyricFontSize;
    TextPiece letters(String text) => TextPiece.letters(
      text,
      metrics
          .measureText(text, fontSize: fontSize, role: ElementRole.lyric)
          .width,
    );

    final pieces = [letters(lyric.text)];
    var sign = lyric.elision;
    for (final syllable in lyric.joinedSyllables) {
      if (sign == null || sign.isEmpty) {
        // The undertie, from the music font: few text faces have one. It is
        // cut for the staff, and brought down to the width of a letter or
        // two of the words it stands among.
        const undertie = SmuflGlyphs.lyricsElision;
        final scale = fontSize / 4;
        pieces.add(
          TextPiece.sign(
            undertie,
            scale,
            metrics.advanceWidth(undertie) * scale,
          ),
        );
      } else {
        pieces.add(letters(sign));
      }
      pieces.add(letters(syllable.text));
      sign = syllable.elision;
    }
    return WrittenLyric._(
      pieces,
      pieces.fold(0, (width, piece) => width + piece.width),
    );
  }

  /// What is printed, from left to right.
  final List<TextPiece> pieces;

  /// How wide all of it is, in staff spaces.
  final double width;
}
