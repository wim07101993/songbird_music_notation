import 'package:songbird_music_notation/src/layout/engraving_style.dart';
import 'package:songbird_music_notation/src/layout/font_metrics.dart';
import 'package:songbird_music_notation/src/layout/glyphs.dart';
import 'package:songbird_music_notation/src/layout/score_layout.dart';
import 'package:songbird_score/songbird_score.dart';

/// One stroke or glyph of a barline, measured from the group's left edge.
class BarlinePiece {
  const BarlinePiece({
    required this.offset,
    required this.thickness,
    required this.isDots,
  });

  /// Distance from the left edge of the barline group to this piece's own left
  /// edge.
  final double offset;

  /// Width of the stroke, or of the dots glyph.
  final double thickness;

  /// True for the repeat dots rather than a vertical line.
  final bool isDots;

  /// Where the centre of the stroke falls, which is where a line is drawn.
  double get centre => offset + thickness / 2;
}

/// How a barline is put together.
///
/// A closing repeat is dots, a thin line and a thick line, and takes about a
/// staff space and a half; a plain barline is a single hairline. Layout has to
/// know which before it can decide where the last note of the measure goes,
/// and the painter has to draw exactly what layout reserved — so both ask this,
/// rather than each carrying its own idea of the geometry.
class BarlineMetrics {
  BarlineMetrics(
    this.pieces,
    this.width,
  );

  /// The strokes and dots, left to right.
  final List<BarlinePiece> pieces;

  /// Total width of the group.
  final double width;

  static final BarlineMetrics none = BarlineMetrics(const [], 0);

  /// Whether [barline] is an ordinary one: no repeat, and no style the source
  /// asked for by name.
  static bool isPlain(Barline barline) =>
      barline.repeat == null && barline.style == BarStyle.regular;

  /// Whether the plain barline closing measure [index] gives way to the one
  /// that opens the measure after it.
  ///
  /// A measure that opens with a repeat carries the division between it and
  /// the one before: its heavy-light stroke is the barline there. Drawing an
  /// ordinary one as well leaves a thin line, a gap, and then the repeat.
  ///
  /// Anything the source asked for by name — a double bar, a closing repeat —
  /// is kept and drawn, and the two stand side by side: but for a double bar
  /// before an opening repeat, see [doubleBarSharesStrokeWithRepeatAfter].
  static bool yieldsToNext(Part part, int index) {
    final own = index < part.measures.length
        ? part.measures[index].rightBarline
        : null;
    if (own != null && !isPlain(own)) return false;
    final next = index + 1;
    if (next >= part.measures.length) return false;
    return part.measures[next].leftBarline != null;
  }

  /// Whether the barline opening measure [index] gives way to the one that
  /// closed the measure before it.
  ///
  /// A `<barline location="left">` that carries nothing of its own — no
  /// repeat, no style the source named — is there to hang a volta's start on,
  /// not to divide the measures. The bar before already ends in a barline, and
  /// drawing this one as well leaves a second thin line a hair past it.
  static bool yieldsToPrevious(Part part, int index) {
    if (index <= 0 || index >= part.measures.length) return false;
    final own = part.measures[index].leftBarline;
    if (own == null) return false;
    if (!isPlain(own)) return false;
    if (yieldsToNext(part, index - 1)) return false;
    final previous = part.measures[index - 1].rightBarline;
    return previous == null ||
        previous.repeat != null ||
        previous.style != BarStyle.none;
  }

  /// Whether the double bar closing measure [index] has its second line in
  /// the heavy stroke of the repeat that opens the measure after it.
  ///
  /// The two are one sign where they meet inside a system, as a closing
  /// repeat and an opening one are: the first line of the double bar, the
  /// heavy stroke where its second line would be, the thin stroke and the
  /// dots. Each drawn whole, they were four strokes in a row with the same
  /// white between every two, which reads as neither.
  static bool doubleBarSharesStrokeWithRepeatAfter(Part part, int index) {
    if (index < 0 || index + 1 >= part.measures.length) return false;
    final own = part.measures[index].rightBarline;
    if (own == null || own.repeat != null) return false;
    if (own.style != BarStyle.lightLight) return false;
    return part.measures[index + 1].leftBarline?.repeat?.direction ==
        RepeatDirection.forward;
  }

  /// The air between the barline closing the measure before [index] and that
  /// measure's own opening barline.
  ///
  /// Nothing when the one before gave way, so the opening repeat stands on the
  /// measure line; a hair's breadth when both are drawn, which is what keeps
  /// the two from touching.
  ///
  /// A closing repeat and an opening one are a single sign, with the thick
  /// stroke shared between them: the opening one reaches back over the stroke
  /// the closing one ended on, and the air is that much less than nothing.
  ///
  /// A double bar gives its second line to the opening repeat, which then
  /// stands on the measure line with no air before it.
  static double separationBefore(Part part, int index, EngravingStyle style) {
    if (index <= 0 || index >= part.measures.length) return 0;
    if (doubleBarSharesStrokeWithRepeatAfter(part, index - 1)) return 0;
    final previous = part.measures[index - 1].rightBarline;
    if (previous?.repeat?.direction == RepeatDirection.backward &&
        part.measures[index].leftBarline?.repeat?.direction ==
            RepeatDirection.forward) {
      return -style.lines.thickBarlineThickness;
    }
    final drawn =
        previous != null &&
        (previous.repeat != null || previous.style != BarStyle.regular);
    return drawn ? style.lines.thinThickBarlineSeparation : 0;
  }

  /// The x the barline opening the measure of [slot] is drawn from.
  ///
  /// On the measure line itself, inside a system: an opening repeat *is* the
  /// barline between the two measures, and standing it off from the line
  /// leaves it hanging in the gap with nothing to divide. At the head of a
  /// system there is no measure before it to divide from, and it stands
  /// between the clef and key reprinted there and the music it repeats.
  static double leftEdgeOfOpeningBarline(
    Part part,
    MeasureSlot slot,
    EngravingStyle style,
    NotationMetrics metrics,
  ) {
    final right = slot.openingBarlineRight;
    if (right == null) {
      return slot.left + separationBefore(part, slot.index, style);
    }
    final barline = part.measures[slot.index].leftBarline;
    if (barline == null || isPlain(barline)) return slot.left;
    return right - BarlineMetrics.of(barline, style, metrics).width;
  }

  /// Measures the barline drawn at the given [location] of a measure.
  factory BarlineMetrics.of(
    Barline? barline,
    EngravingStyle style,
    NotationMetrics metrics,
  ) {
    final barStyle = barline?.style ?? BarStyle.regular;
    if (barStyle == BarStyle.none && barline?.repeat == null) {
      return BarlineMetrics.none;
    }

    final thin = style.lines.thinBarlineThickness;
    final thick = style.lines.thickBarlineThickness;
    final separation = style.lines.thinThickBarlineSeparation;
    final dotsWidth = metrics.advanceWidth(NotationGlyphs.repeatDots);
    final dotsGap = style.lines.repeatBarlineDotSeparation;

    final repeat = barline?.repeat;
    final opensRepeat = repeat?.direction == RepeatDirection.forward;

    final pieces = <BarlinePiece>[];
    var cursor = 0.0;

    void add(double thickness, {bool isDots = false}) {
      pieces.add(
        BarlinePiece(offset: cursor, thickness: thickness, isDots: isDots),
      );
      cursor += thickness;
    }

    // A closing repeat reads dots, thin, thick; an opening one reads the same
    // backwards.
    if (repeat != null && !opensRepeat) {
      add(dotsWidth, isDots: true);
      cursor += dotsGap;
    }

    final strokes = _strokesFor(
      repeat == null
          ? barStyle
          : (opensRepeat ? BarStyle.heavyLight : BarStyle.lightHeavy),
      thin: thin,
      thick: thick,
    );
    for (var i = 0; i < strokes.length; i++) {
      if (i > 0) cursor += separation;
      add(strokes[i]);
    }

    if (repeat != null && opensRepeat) {
      cursor += dotsGap;
      add(dotsWidth, isDots: true);
    }

    return BarlineMetrics(pieces, cursor);
  }

  /// The vertical strokes a bar style is drawn with, left to right.
  static List<double> _strokesFor(
    BarStyle style, {
    required double thin,
    required double thick,
  }) => switch (style) {
    BarStyle.lightHeavy => [thin, thick],
    BarStyle.heavyLight => [thick, thin],
    BarStyle.lightLight => [thin, thin],
    BarStyle.heavyHeavy => [thick, thick],
    BarStyle.heavy => [thick],
    BarStyle.none => const [],
    _ => [thin],
  };
}
