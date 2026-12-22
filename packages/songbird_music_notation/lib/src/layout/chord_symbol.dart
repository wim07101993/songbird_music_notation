import 'package:songbird_music_notation/src/layout/engraving_style.dart';
import 'package:songbird_music_notation/src/layout/font_metrics.dart';
import 'package:songbird_music_notation/src/layout/glyphs.dart';
import 'package:songbird_music_notation/src/layout/layout_elements.dart';
import 'package:songbird_score/songbird_score.dart';
import 'package:songbird_smufl/songbird_smufl.dart';

/// A chord symbol as it is written: its pieces, left to right, and how wide
/// they come to.
///
/// Spacing and drawing both have to know it. A symbol is drawn from the note
/// it stands over, and the room between that note and the next symbol's has to
/// be the room the symbol takes, or `Cmaj9` over a quarter note is printed
/// across the `Bm7b5` over the next.
class WrittenChordSymbol {
  const WrittenChordSymbol._(
    this.pieces,
    this.width,
  );

  /// Works out how [harmony] is written in the faces and sizes of [style].
  ///
  /// A sharp or a flat comes from the music font: the text faces a reader has
  /// installed mostly do not carry one, and the ones that do draw it at the
  /// size of a letter rather than of an accidental.
  factory WrittenChordSymbol.of(
    Harmony harmony, {
    required EngravingStyle style,
    required NotationMetrics metrics,
  }) {
    final fontSize = style.chordFontSize;
    final pieces = <ChordSymbolPiece>[];

    void addText(String text) {
      if (text.isEmpty) return;
      pieces.add(
        ChordSymbolText(
          text,
          metrics
              .measureText(
                text,
                fontSize: fontSize,
                role: ElementRole.chordSymbol,
              )
              .width,
        ),
      );
    }

    void addAlteration(double alter) {
      final type = AccidentalType.forAlteration(alter);
      if (type == null || alter == 0) return;
      final glyph = NotationGlyphs.accidental(type);
      const scale = 0.62;
      pieces.add(
        ChordSymbolGlyph(
          glyph,
          scale,
          metrics.advanceWidth(glyph) * scale + 0.1,
        ),
      );
    }

    if (harmony.kind == ChordKind.none) {
      // "No chord" names no root. A file still has to give one, because the
      // format asks for it, and printing it turns `N.C.` into `CN.C.`.
      addText(harmony.symbol);
    } else {
      addText(harmony.root.step.name.toUpperCase());
      addAlteration(harmony.root.alter);
      addText(harmony.suffix);

      final bass = harmony.bass;
      if (bass != null) {
        addText('/${bass.step.name.toUpperCase()}');
        addAlteration(bass.alter);
      }
    }

    var width = 0.0;
    for (final piece in pieces) {
      width += piece.width;
    }
    return WrittenChordSymbol._(pieces, width);
  }

  final List<ChordSymbolPiece> pieces;
  final double width;
}

/// One part of a written chord symbol.
sealed class ChordSymbolPiece {
  const ChordSymbolPiece(
    this.width,
  );

  final double width;
}

class ChordSymbolText extends ChordSymbolPiece {
  const ChordSymbolText(
    this.text,
    super.width,
  );

  final String text;
}

class ChordSymbolGlyph extends ChordSymbolPiece {
  const ChordSymbolGlyph(
    this.glyph,
    this.scale,
    super.width,
  );

  final SmuflGlyph glyph;
  final double scale;
}
