import 'dart:math' as math;

import 'package:songbird_music_notation/src/layout/barline_metrics.dart';
import 'package:songbird_music_notation/src/layout/chord_shape.dart';
import 'package:songbird_music_notation/src/layout/chord_symbol.dart';
import 'package:songbird_music_notation/src/layout/engraving_style.dart';
import 'package:songbird_music_notation/src/layout/font_metrics.dart';
import 'package:songbird_music_notation/src/layout/glyphs.dart';
import 'package:songbird_music_notation/src/layout/written_lyric.dart';
import 'package:songbird_score/songbird_score.dart';

/// One vertical slice of a measure: everything that starts at the same moment,
/// across every part.
///
/// Parts have to line up — a note on beat three of the flute part must sit
/// directly above beat three of the cello — so spacing is decided for the score
/// as a whole and then used by every part.
class SpacingColumn {
  SpacingColumn(
    this.position,
  );

  /// When this column happens, as an offset into the measure.
  final Fraction position;

  /// How far the widest thing here reaches left of the column's x, mostly
  /// accidentals.
  double leftExtent = 0;

  /// How much of [leftExtent] is finger numbers, standing before everything
  /// else here. A number is small enough to be written in the white that is
  /// kept between two notes, so only what does not fit there moves the notes
  /// apart.
  double fingeringExtent = 0;

  /// How far the widest thing reaches right, mostly the notehead and its dots.
  double rightExtent = 0;

  /// Distance to the next column, filled in by [MeasureSpacing].
  double advance = 0;

  /// x of this column relative to the start of the measure's music.
  double x = 0;

  /// The shortest duration starting here, which is what the space to the next
  /// column is based on.
  Fraction shortestDuration = Fraction.zero;
}

/// The horizontal plan for one measure across the whole score.
class MeasureSpacing {
  MeasureSpacing({
    required this.index,
    required this.columns,
    required this.leadingWidth,
    required this.headExtent,
    required this.trailingWidth,
    required this.barlineReserve,
    required this.naturalWidth,
    required this.hasClefChange,
    required this.hasKeyChange,
    required this.hasTimeChange,
  });

  final int index;

  /// The columns, in time order.
  final List<SpacingColumn> columns;

  /// Space before the first note for clefs, keys and time signatures printed
  /// inside this measure.
  final double leadingWidth;

  /// How far the first thing in the measure reaches left of the note it hangs
  /// from — an accidental, or a second in a chord drawn across the stem.
  ///
  /// Part of [leadingWidth] already. It is kept separately because a system
  /// reprints its clef and key in front of the measure, and that reservation
  /// has to hold this as well or the first note is drawn back over them.
  final double headExtent;

  /// Space after the last note, up to and including the barline.
  final double trailingWidth;

  /// The tail end of [trailingWidth]: the gap before the barline plus the
  /// barline itself, with nothing of the last note in it.
  ///
  /// It is what separates the right edge of the measure from the right edge of
  /// its music, so anything that wants to sit inside the music — a centred
  /// whole-measure rest — measures back from here.
  final double barlineReserve;

  /// The width the measure wants when nothing is stretched.
  final double naturalWidth;

  final bool hasClefChange;
  final bool hasKeyChange;
  final bool hasTimeChange;

  /// How much of [naturalWidth] can be stretched when a system is justified.
  ///
  /// Furniture keeps its size; only the space between notes grows, which is
  /// why a measure holding one whole note stretches more readily than one
  /// packed with sixteenths.
  double get flexibleWidth =>
      math.max(0, naturalWidth - leadingWidth - trailingWidth);
}

/// Works out how wide each measure wants to be, and where within it each
/// moment falls.
///
/// The rule is the one engravers use: space grows with duration, but far more
/// slowly than duration does. A half note gets more room than a quarter, not
/// twice as much, because the eye reads rhythm from relative spacing and a
/// literal mapping leaves whole notes marooned in white space.
class SpacingEngine {
  SpacingEngine({
    required this.style,
    required this.metrics,
  });

  final EngravingStyle style;
  final NotationMetrics metrics;

  /// Plans measure [index] across every part of [score].
  ///
  /// [directionSpans] holds the 8va lines of each part, in the order of the
  /// parts. A note under one is written an octave from where its clef alone
  /// would put it, which can turn its stem and its flag the other way; left
  /// out, such notes are given the room they would need without the line.
  MeasureSpacing planMeasure(
    Score score,
    int index,
    List<MusicalContext> contexts, {
    List<DirectionSpans>? directionSpans,
  }) {
    final columns = <Fraction, SpacingColumn>{};
    // Grace notes are laid backwards from the beat one after another, so the
    // room a moment needs for them is what they add up to and not the widest
    // of them. Kept per staff of a part, since that is how they are laid out.
    final graceWidth = <(int, int, Fraction), double>{};
    // How far the notes at a moment are drawn to the left of it, per staff of
    // a part as well: it is where a run of grace notes before them ends.
    final inkLeft = <(int, int, Fraction), double>{};
    // How far each column reaches left before its finger numbers are counted.
    final withoutFingering = <SpacingColumn, double>{};
    var hasClefChange = false;
    var hasKeyChange = false;
    var hasTimeChange = false;
    var furniture = 0.0;
    var rightBarline = 0.0;
    var leftBarline = 0.0;

    for (var partIndex = 0; partIndex < score.parts.length; partIndex++) {
      final part = score.parts[partIndex];
      if (index >= part.measures.length) continue;
      final measure = part.measures[index];
      final context = contexts[partIndex];

      rightBarline = math.max(
        rightBarline,
        BarlineMetrics.of(measure.rightBarline, style, metrics).width,
      );
      // An opening repeat is the barline for its own boundary, so it stands on
      // the measure line and takes only its own width. It is only held off
      // when the measure before closes with a mark of its own, and then only
      // by a hair, to keep the two from touching.
      if (measure.leftBarline != null &&
          !BarlineMetrics.yieldsToPrevious(part, index)) {
        leftBarline = math.max(
          leftBarline,
          BarlineMetrics.of(measure.leftBarline, style, metrics).width +
              BarlineMetrics.separationBefore(part, index, style),
        );
      }

      final opening = measure.attributesOrNull;
      if (opening != null && index > 0) {
        var width = 0.0;
        if (opening.clefs.isNotEmpty) {
          hasClefChange = true;
          width +=
              (metrics.advanceWidth(
                    NotationGlyphs.clef(opening.clefs.values.first),
                  ) +
                  style.clefGap) *
              style.clefChangeScale;
        }
        if (opening.keys.isNotEmpty) {
          hasKeyChange = true;
          width += keySignatureWidth(opening.keys.values.first);
        }
        if (opening.time != null && opening.printTime) {
          hasTimeChange = true;
          width += timeSignatureWidth(opening.time!) + style.timeGap;
        }
        furniture = math.max(furniture, width);
      }

      for (final event in measure.timedEvents) {
        // A note the file says to print neither ink nor space for takes no
        // column of its own: it is the realisation of something that is drawn
        // another way, and spacing it out would stretch the measure to hold
        // music nobody can see.
        if (!_takesSpace(event)) continue;
        final column = columns.putIfAbsent(
          event.position,
          () => SpacingColumn(event.position),
        );
        final extents = _extentsOf(
          event,
          context,
          measure,
          directionSpans?[partIndex],
        );
        if (event is Chord && event.isGrace) {
          final key = (partIndex, event.staff, event.position);
          graceWidth[key] = (graceWidth[key] ?? 0) + extents.left;
        } else {
          column.leftExtent = math.max(column.leftExtent, extents.left);
          withoutFingering[column] = math.max(
            withoutFingering[column] ?? 0,
            extents.left - extents.fingering,
          );
          if (event is Chord) {
            final key = (partIndex, event.staff, event.position);
            inkLeft[key] = math.max(inkLeft[key] ?? 0, extents.ink);
          }
        }
        column.rightExtent = math.max(column.rightExtent, extents.right);
        if (column.shortestDuration.isZero ||
            (event.duration.isPositive &&
                event.duration < column.shortestDuration)) {
          column.shortestDuration = event.duration;
        }
      }
    }

    // A chord symbol may stand where nobody plays: the chords of an
    // accompaniment over a held note, or over a measure of rest. It needs a
    // place of its own then, or every one of them is written over the note
    // before it, on top of each other.
    for (final part in score.parts) {
      if (index >= part.measures.length) continue;
      final measure = part.measures[index];
      // Where the notes and rests end, asked of them alone: the symbols are
      // written at moments of their own, and counted in, the last one of a
      // measure that holds nothing else was always the one past the end.
      final played = measure.timedEvents;
      var playedUntil = Fraction.zero;
      for (final event in played) {
        if (event.endPosition > playedUntil) playedUntil = event.endPosition;
      }
      for (final harmony in measure.events.whereType<Harmony>()) {
        // One written after the last note has nothing sounding under it, and
        // stays with that note.
        if (played.isNotEmpty && harmony.position >= playedUntil) continue;
        columns.putIfAbsent(
          harmony.position,
          () => SpacingColumn(harmony.position),
        );
      }
    }

    for (final entry in graceWidth.entries) {
      final column = columns[entry.key.$3];
      if (column == null) continue;
      // The run ends where the note it leads into begins, which is before
      // that note's accidental and its finger number and not across them.
      final reach = entry.value + (inkLeft[entry.key] ?? 0);
      column.leftExtent = math.max(column.leftExtent, reach);
      withoutFingering[column] = math.max(
        withoutFingering[column] ?? 0,
        reach,
      );
    }
    for (final column in columns.values) {
      column.fingeringExtent =
          column.leftExtent - (withoutFingering[column] ?? 0);
    }

    // A measure that prints a clef or a key at its head gives that the closer
    // gap; one that starts straight into the music gives a note's worth of air.
    final leading =
        leftBarline +
        (furniture > 0
            ? style.measureFurnitureGap + furniture
            : style.measureLeftPadding);
    // A plain barline is a hairline, a closing repeat is a stack of strokes
    // and dots; the measure has to end far enough before the barline to hold
    // whichever it is, or the last note's flag lands on top of it.
    final trailing =
        style.barlineGap +
        math.max(rightBarline, style.lines.thinBarlineThickness);

    final ordered = columns.values.toList()
      ..sort((a, b) => a.position.compareTo(b.position));

    // A measure with nothing in it still needs room to be seen.
    if (ordered.isEmpty) {
      final width = leading + style.spacingWidth + trailing;
      return MeasureSpacing(
        index: index,
        columns: const [],
        leadingWidth: leading,
        headExtent: 0,
        trailingWidth: trailing,
        barlineReserve: trailing,
        naturalWidth: width,
        hasClefChange: hasClefChange,
        hasKeyChange: hasKeyChange,
        hasTimeChange: hasTimeChange,
      );
    }

    var x = 0.0;
    for (var i = 0; i < ordered.length; i++) {
      final column = ordered[i];
      column.x = x;
      if (i == ordered.length - 1) break;
      final next = ordered[i + 1];
      final duration = next.position - column.position;
      final ideal = durationSpace(duration);
      // The white kept between two notes is where a finger number is
      // written, when it fits there with a little white of its own before it.
      final white = math.max(
        style.minimumNoteSpacing * 0.4 - next.fingeringExtent,
        _whiteBeforeFingering,
      );
      final minimum = column.rightExtent + next.leftExtent + white;
      column.advance = math.max(ideal, minimum);
      x += column.advance;
    }

    // A chord symbol is written from the note it stands over, and takes the
    // room its letters take whatever the note is worth: `Cmaj9` over a
    // quarter is wider than the quarter. Spaced for the notes alone, a
    // measure that changes chord on every beat prints its symbols one across
    // the other. So the notes between two symbols are moved apart until the
    // first symbol ends before the second begins.
    for (final part in score.parts) {
      if (index >= part.measures.length) continue;
      final harmonies =
          part.measures[index].events.whereType<Harmony>().toList()
            ..sort((a, b) => a.position.compareTo(b.position));
      if (harmonies.isEmpty) continue;

      // The column each symbol is drawn from: the one at its own moment, or
      // failing that the last one before it, which is where a slot puts a
      // moment nothing was written at.
      final columnOf = [
        for (final harmony in harmonies)
          math.max(
            0,
            ordered.lastIndexWhere(
              (column) => column.position <= harmony.position,
            ),
          ),
      ];
      final needed = [
        for (final harmony in harmonies)
          WrittenChordSymbol.of(harmony, style: style, metrics: metrics).width +
              _chordSymbolGap,
      ];

      for (var i = 0; i + 1 < harmonies.length; i++) {
        final from = columnOf[i];
        final to = columnOf[i + 1];
        // Two symbols over one note have no notes between them to move.
        if (to <= from) continue;
        final room = ordered[to].x - ordered[from].x;
        if (room >= needed[i] || room <= 0) continue;
        final widen = needed[i] / room;
        for (var c = from; c < to; c++) {
          ordered[c].advance *= widen;
        }
        for (var c = 1; c < ordered.length; c++) {
          ordered[c].x = ordered[c - 1].x + ordered[c - 1].advance;
        }
      }

      // The last symbol of the measure has nothing after it to move, so the
      // measure itself is made long enough to hold it: the next measure opens
      // with a symbol of its own more often than not, and at the end of a
      // system there is only the edge of the page.
      final lastColumn = ordered[columnOf.last];
      final room =
          ordered.last.x - lastColumn.x + ordered.last.rightExtent + trailing;
      if (room < needed.last) {
        ordered.last.rightExtent += needed.last - room;
      }
    }

    // The first thing in the measure may reach left of the note it belongs to
    // — an accidental does, and a microtone's is wider than a sharp — and that
    // has to be room the measure asked for. Left out, the accidental was drawn
    // back over the time signature in front of it.
    final head = leading + ordered.first.leftExtent;

    final last = ordered.last;
    final totalTrailing = last.rightExtent + trailing;
    return MeasureSpacing(
      index: index,
      columns: ordered,
      leadingWidth: head,
      headExtent: ordered.first.leftExtent,
      trailingWidth: totalTrailing,
      barlineReserve: trailing,
      naturalWidth: head + last.x + totalTrailing,
      hasClefChange: hasClefChange,
      hasKeyChange: hasKeyChange,
      hasTimeChange: hasTimeChange,
    );
  }

  /// The white kept between one chord symbol and the next, so that two of
  /// them read as two.
  static const double _chordSymbolGap = 0.8;

  /// The white left before a finger number, between it and the note before.
  static const double _whiteBeforeFingering = 0.25;

  /// The ideal space for a note lasting [duration], in staff spaces.
  double durationSpace(Fraction duration) {
    if (!duration.isPositive) return style.minimumNoteSpacing;
    final quarters = duration.toDouble() * 4;
    final scaled =
        style.spacingWidth * math.pow(quarters, style.spacingExponent);
    return math.max(style.minimumNoteSpacing, scaled);
  }

  /// How wide a key signature is, including the gap after it.
  double keySignatureWidth(KeySignature key) {
    final count = key.alteredSteps.length;
    if (count == 0) return 0;
    final glyph = NotationGlyphs.keyAccidental(sharp: key.fifths > 0);
    return count * (metrics.advanceWidth(glyph) + style.keyGap) + style.clefGap;
  }

  /// How wide a time signature is, not counting the gap after it.
  double timeSignatureWidth(TimeSignature time) {
    if (time.symbol == TimeSymbol.common || time.symbol == TimeSymbol.cut) {
      return metrics.advanceWidth(NotationGlyphs.commonTime);
    }
    final top = '${time.beats}';
    final bottom = '${time.beatType}';
    final digits = math.max(top.length, bottom.length);
    return digits * metrics.advanceWidth(NotationGlyphs.timeSignatureDigit(0));
  }

  /// How far to the right of a chord's origin its flag reaches, or zero for a
  /// chord that carries no flag.
  double _flagExtent(Chord chord, {required bool stemUp}) {
    if (chord.isBeamed || !chord.printStem) return 0;
    if (chord.rhythm.type.flagCount == 0) return 0;
    final flag = NotationGlyphs.flag(chord.rhythm.type, stemUp: stemUp);
    if (flag == null) return 0;
    final notehead = NotationGlyphs.notehead(chord.rhythm.type);
    final stemX = stemUp
        ? metrics.stemUpAnchor(notehead).dx
        : metrics.stemDownAnchor(notehead).dx;
    return stemX + metrics.glyphRight(flag);
  }

  /// How far [chord] is drawn to the left of the place it stands at: a
  /// notehead across the stem, a parenthesis, its accidentals and finger
  /// numbers, the wavy line of a spread chord. A run of grace notes before
  /// the chord ends there.
  ///
  /// [spans] are the lines of the chord's part, as for [planMeasure].
  double inkLeftOf(
    Chord chord,
    MusicalContext context,
    Measure measure,
    DirectionSpans? spans,
  ) => _extentsOf(chord, context, measure, spans).ink;

  /// How much room [grace] takes in the run of grace notes before a note:
  /// what it has before its notehead, as [inkLeftOf] measures it, the
  /// notehead, and the air after that.
  ///
  /// [spans] are the lines of the chord's part, as for [planMeasure].
  double graceNoteWidth(
    Chord grace,
    MusicalContext context,
    Measure measure,
    DirectionSpans? spans,
  ) => _extentsOf(grace, context, measure, spans).left;

  /// Whether [event] asks for room on the page.
  static bool _takesSpace(MusicalEvent event) => switch (event) {
    final Chord chord => chord.takesSpace,
    final Rest rest => rest.printObject || rest.printSpacing,
    _ => true,
  };

  /// How far [event] reaches to either side of its column.
  _Extents _extentsOf(
    MusicalEvent event,
    MusicalContext context,
    Measure measure,
    DirectionSpans? spans,
  ) {
    switch (event) {
      case final Chord chord:
        // Under an 8va the notes are written an octave lower than the clef
        // at the head of the staff would put them, and it is where they are
        // written that turns a stem up or down.
        final staffClef = context.clefFor(chord.staff);
        final clef = staffClef.copyWith(
          octaveChange:
              staffClef.octaveChange +
              (spans?.octavesWrittenBelowSounding(chord) ?? 0),
        );
        final glyph = NotationGlyphs.notehead(
          chord.rhythm.type,
          shape: chord.notes.first.notehead,
          filled: chord.notes.first.filledNotehead,
        );
        final scale = chord.isGrace
            ? style.graceNoteScale
            : chord.isCueSized
            ? style.cueNoteScale
            : 1.0;
        final dotsWidth = chord.rhythm.dots > 0
            ? style.dotGap +
                  chord.rhythm.dots *
                      (metrics.advanceWidth(NotationGlyphs.augmentationDot) +
                          style.dotSpacing)
            : 0.0;
        var right = metrics.advanceWidth(glyph) * scale + dotsWidth;

        final shape = ChordShape.of(
          chord,
          measure,
          clef,
          lineCount: context.detailsFor(chord.staff).staffLines,
        );

        // A flag hangs off the side of the stem and reaches further than the
        // notehead does. Leaving it out is what lets an eighth note's flag
        // fall across the barline after it. Which side that is, is asked of
        // the shape the chord is drawn in: a second answer to it here was a
        // different one on every staff that has not five lines.
        right = math.max(
          right,
          _flagExtent(chord, stemUp: shape.stemUp) * scale,
        );

        var left = 0.0;

        // A syllable is usually wider than the note above it, and two notes
        // spaced only for their noteheads would run their lyrics together.
        // Widening the column to hold the text is what keeps a vocal line
        // readable.
        for (final lyric in chord.lyrics) {
          if (lyric.text.isEmpty && lyric.joinedSyllables.isEmpty) continue;
          final width = WrittenLyric.of(
            lyric,
            style: style,
            metrics: metrics,
          ).width;
          final overhang = (width - right) / 2;
          if (overhang > 0) {
            left = math.max(left, overhang);
            right += overhang;
          }
        }

        // A second in a chord is drawn across the stem, a whole notehead to
        // one side of where the chord itself stands. Left out of the
        // reservation it reaches into the measure's own leading, and at the
        // head of a system that is the clef.
        final headWidth = metrics.advanceWidth(glyph) * scale;
        // A second drawn across the stem puts a notehead a whole head left of
        // where the chord stands, and the accidentals go left of that again.
        var reach = shape.reachesLeft ? headWidth : 0.0;
        // To the right of the stem it is the dots that go past it. Not on a
        // tablature, where the figures of a chord stand over each other on
        // their strings and none is set aside.
        if (shape.reachesRight && staffClef.sign != ClefSign.tab) {
          right = math.max(right, headWidth * 2 + dotsWidth);
        }

        // A notehead in parentheses is wider by one on each side, and the
        // accidentals and the dots stand outside them.
        if (chord.notes.any((note) => note.parentheses && note.printObject)) {
          reach +=
              ChordShape.parenthesisGap * scale +
              metrics.glyphSize(NotationGlyphs.noteheadParenthesisLeft).width *
                  scale;
          right +=
              ChordShape.parenthesisGap * scale +
              metrics.glyphSize(NotationGlyphs.noteheadParenthesisRight).width *
                  scale;
        }
        left = math.max(left, reach);

        // And a voice that steps out of another's way needs the room it steps
        // into, or it is drawn back over the note before it.
        final aside = ChordShape.stepsAsideIn(
          chord,
          measure,
          clef,
          lineCount: context.detailsFor(chord.staff).staffLines,
        );
        if (aside) left += headWidth;
        // Its dots go past the notes of the voice it stepped aside for, and
        // so past the one of them that is across the stem of that voice.
        if (aside &&
            dotsWidth > 0 &&
            ChordShape.otherVoiceReachesRightIn(
              chord,
              measure,
              clef,
              lineCount: context.detailsFor(chord.staff).staffLines,
            )) {
          right = math.max(right, headWidth * 2 + dotsWidth);
        }

        // A chord to be spread carries a wavy line down its left side.
        final spread = chord.arpeggiate || chord.nonArpeggiate
            ? style.arpeggioGap +
                  (chord.nonArpeggiate
                      ? style.arpeggioHook
                      : metrics.glyphSize(NotationGlyphs.arpeggiate).width)
            : 0.0;
        left += spread;

        // How far the chord's own ink goes to the left: its noteheads, and
        // then its accidentals.
        var ink = reach;
        final columns = AccidentalColumns.forChord(chord, clef);
        if (columns.columnCount > 0) {
          // A column is as wide as the widest accidental in it, and they
          // stand one after another out from the notes.
          final columnWidths = List.filled(columns.columnCount, 0.0);
          for (final note in chord.notes) {
            final accidental = note.accidental;
            final column = columns.columnOf[note];
            if (accidental == null || column == null) continue;
            var width = metrics.advanceWidth(
              NotationGlyphs.accidental(accidental.type),
            );
            if (accidental.parentheses) {
              width +=
                  metrics.advanceWidth(
                    NotationGlyphs.accidentalParenthesisLeft,
                  ) +
                  metrics.advanceWidth(
                    NotationGlyphs.accidentalParenthesisRight,
                  );
            }
            columnWidths[column] = math.max(columnWidths[column], width);
          }
          for (final width in columnWidths) {
            ink += (width + style.accidentalGap) * scale;
          }
        }
        // The line of a spread chord stands before the accidentals, so the
        // room for the one is on top of the room for the others. And a chord
        // that has stepped aside has taken its accidentals with it.
        left = math.max(left, ink + (aside ? headWidth : 0) + spread);
        // All of it that is drawn, which a syllable hanging out under the
        // note is not: a grace note may stand over that.
        var drawn = math.max(reach, ink) + (aside ? headWidth : 0) + spread;

        // The finger that stops a note is written before its notehead, and
        // before everything else the note has there. Left out of the
        // reservation it is written over the note before, which in guitar
        // music, where most notes carry one, is every other note. A staff of
        // fret numbers prints none.
        var fingering = 0.0;
        if (staffClef.sign != ClefSign.tab) {
          final topLine = (context.detailsFor(chord.staff).staffLines - 1) * 2;
          var widest = 0.0;
          var beside = 0;
          var besideHere = 0;
          var pastLedger = false;
          int? below;
          for (final note in shape.notes) {
            final finger = note.fingering;
            final pitch = note.displayPitch;
            if (finger == null || finger.isEmpty) continue;
            if (pitch == null || !note.printObject) continue;
            final figure = NotationGlyphs.fingering(finger);
            widest = math.max(
              widest,
              figure == null
                  ? metrics
                        .measureText(
                          finger,
                          fontSize: style.textFontSize * 0.8 * scale,
                        )
                        .width
                  : metrics.glyphSize(figure).width *
                        ChordShape.fingeringScale *
                        scale,
            );
            // Two numbers on notes a second apart, or on the same note twice,
            // cannot stand one above the other: the upper one is set to the
            // left of the lower, and takes the room again.
            final position = clef.staffPositionOf(pitch);
            besideHere = below != null && position - below <= 1
                ? besideHere + 1
                : 1;
            beside = math.max(beside, besideHere);
            below = position;
            // A ledger line reaches past its notehead, and the number stands
            // clear of it.
            if (position < -1 || position > topLine + 1) pastLedger = true;
          }
          if (beside > 0) {
            final withFingering =
                ink +
                (aside ? headWidth : 0) +
                spread +
                (pastLedger ? style.ledgerLineExtension * scale : 0) +
                beside * (ChordShape.fingeringGap * scale + widest);
            if (withFingering > left) {
              fingering = withFingering - left;
              left = withFingering;
            }
            drawn = math.max(drawn, withFingering);
          }
        }
        // A grace note is drawn before the beat rather than on it, so the
        // room it needs is to the left: counted as width on the beat it would
        // be drawn straight through the note it decorates. It is the room of
        // what the grace note has before it, its notehead and the air after
        // that, which reaches as far as a ledger line does: a grace note
        // above the staff and the chord it decorates both carry them, and
        // set a notehead apart the two sets read as a single line.
        if (chord.isGrace) {
          return _Extents(
            drawn + headWidth + style.dotGap + style.ledgerLineExtension,
            0,
            ink: drawn,
          );
        }
        return _Extents(left, right, fingering: fingering, ink: drawn);
      case final Rest rest:
        final glyph = NotationGlyphs.rest(
          rest.isMeasureRest ? NoteType.whole : rest.rhythm.type,
        );
        var right = metrics.advanceWidth(glyph);
        if (!rest.isMeasureRest && rest.rhythm.dots > 0) {
          right +=
              style.dotGap +
              rest.rhythm.dots *
                  (metrics.advanceWidth(NotationGlyphs.augmentationDot) +
                      style.dotSpacing);
        }
        return _Extents(0, right);
      default:
        return const _Extents(0, 0);
    }
  }
}

class _Extents {
  const _Extents(
    this.left,
    this.right, {
    this.fingering = 0,
    this.ink = 0,
  });

  final double left;
  final double right;

  /// How much of [left] is finger numbers.
  final double fingering;

  /// How far the event is drawn to the left, which is [left] less the room
  /// kept there for something written under or over it.
  final double ink;
}
