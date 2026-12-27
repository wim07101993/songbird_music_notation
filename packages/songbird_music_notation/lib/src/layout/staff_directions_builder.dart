import 'dart:math' as math;
import 'dart:ui';

import 'package:songbird_music_notation/src/layout/drawn_elements.dart';
import 'package:songbird_music_notation/src/layout/engraving_style.dart';
import 'package:songbird_music_notation/src/layout/font_metrics.dart';
import 'package:songbird_music_notation/src/layout/glyphs.dart';
import 'package:songbird_music_notation/src/layout/layout_elements.dart';
import 'package:songbird_music_notation/src/layout/staff_geometry.dart';
import 'package:songbird_music_notation/src/layout/staff_measure.dart';
import 'package:songbird_score/songbird_score.dart';
import 'package:songbird_smufl/songbird_smufl.dart';

/// Places and draws the directions of one staff of one system: its dynamics
/// and hairpins, the words, the tempo and rehearsal marks, the segno and the
/// coda, and the lines an 8va or a bracket runs along the staff.
///
/// What a direction opens and a later one closes, a hairpin or one of those
/// lines, is drawn from where it begins to where it ends, and has its two
/// ends told by [directionSpans]: its end is not a mark with a place of its
/// own.
///
/// They are read along the system, not note by note, and so they are not
/// drawn as they are met. The staff hands each measure's over with
/// [addDirectionsOf], and asks for all of them with [draw] once its notes
/// are in [drawn], which is where these are set clear of them.
class StaffDirectionsBuilder {
  StaffDirectionsBuilder({
    required this.drawn,
    required this.style,
    required this.metrics,
    required this.geometry,
    required this.staffNumber,
    required this.directionSpans,
    required this.systemWidth,
    required this.rightMargin,
  });

  /// What is drawn on the staff, to which the directions are added.
  final DrawnElements drawn;
  final EngravingStyle style;
  final NotationMetrics metrics;
  final StaffGeometry geometry;

  /// The number of the staff within its part, counted from one.
  final int staffNumber;

  /// The lines along the staff of the part: its 8va lines, its brackets
  /// and its hairpins.
  final DirectionSpans directionSpans;

  /// How wide the system is, and where the page ends: the same unless a
  /// measure too long for the page takes the staff past the margin.
  final double systemWidth;
  final double rightMargin;

  final List<_PendingDirection> _pendingDirections = [];

  /// The measures of the staff on this system, and where a line that began
  /// on the system before picks up again: set by [draw].
  List<StaffMeasure> _entries = const [];
  double _continuedFromX = 0;

  /// Draws the directions taken note of, and what reaches this system of
  /// the lines begun on an earlier one.
  ///
  /// [entries] are the measures of the staff on this system and
  /// [continuedFromX] is where a line from the system before picks up again.
  /// What is written over the staff comes no nearer to it than [above], and
  /// what is written under it no nearer than [below].
  void draw({
    required List<StaffMeasure> entries,
    required double continuedFromX,
    required double above,
    required double below,
  }) {
    _entries = entries;
    _continuedFromX = continuedFromX;
    // Before the directions of this system, which then find these in their
    // way and stand clear of them like anything else already drawn.
    _drawSpansContinued();
    _placeDirections(above: true, edge: above);
    _placeDirections(above: false, edge: below);
  }

  /// How big the glyphs printed among words are drawn.
  ///
  /// A segno, a coda or the note in a tempo mark is a mark on the page rather
  /// than a note on the staff: at full size they tower over the words beside
  /// them and read as something being played.
  static const double _markScale = 0.75;

  /// Takes note of the directions in [entry] that belong on this staff, to
  /// be drawn when the notes of the system are.
  ///
  /// A dynamic or a hairpin is the piano's, not its right hand's. Left on the
  /// staff its MusicXML happened to name, the crescendo under one hand ends up
  /// at a different height from the one under the other, and a tempo mark
  /// attached to the lower staff is printed in the middle of the instrument.
  /// So the whole part's directions are gathered onto one staff — the top one
  /// for anything placed above, the bottom one for anything below — where they
  /// stack outwards from the music on a single baseline.
  ///
  /// For a part on one staff this is simply that staff, and nothing changes.
  void addDirectionsOf(StaffMeasure entry) {
    final staffCount = math.max(1, entry.context.staffCount);
    // In the order they happen, and for two at one moment the order the
    // measure holds them in. A sort alone does not keep that order.
    final directions =
        [
          for (final (index, event) in entry.measure.events.indexed)
            if (event is Direction) (index, event),
        ]..sort((a, b) {
          final byMoment = a.$2.position.compareTo(b.$2.position);
          return byMoment != 0 ? byMoment : a.$1.compareTo(b.$1);
        });
    for (final (_, direction) in directions) {
      if (_staffPrinting(direction, staffCount) != staffNumber) continue;
      // The end of a line is drawn with the line, from where it started.
      if (directionSpans.onlyCloses(direction)) continue;
      var x = entry.slot.xFor(direction.position);
      // An 8va moves the notes from the moment it is written at onwards. A
      // file may write that moment between two notes, set back from the
      // second by an offset, and the nearest place on the page before it is
      // then the first of them, which the line does not move: the sign goes
      // over the first note it does.
      if (_opensOctaveLine(direction) &&
          !entry.slot.columnPositions.containsKey(direction.position)) {
        final firstMoved = entry.measure
            .eventsOnStaff(direction.staff)
            .whereType<Chord>()
            .where((chord) => chord.position >= direction.position)
            .firstOrNull;
        // Written after the last note of the measure, the first it moves is
        // in the next one: the sign stands at the end of this one, past the
        // note it does not move.
        x = firstMoved == null
            ? entry.slot.musicRight
            : entry.slot.xFor(firstMoved.position);
      }
      _pendingDirections.add(_PendingDirection(direction: direction, x: x));
    }
  }

  bool _opensOctaveLine(Direction direction) => direction.types.any(
    (type) =>
        type is OctaveShiftDirection &&
        directionSpans.openedBy(direction, type) != null,
  );

  /// The staff of the part [direction] is printed on.
  ///
  /// The top one for anything placed above and the bottom one for anything
  /// below — except an 8va, which is not the instrument's but one hand's: it
  /// says how to read the notes of the staff it is written over, and printed
  /// over the other hand it would say that of the wrong notes.
  int _staffPrinting(Direction direction, int staffCount) {
    final movesNotes = _opensOctaveLine(direction);
    if (movesNotes) return direction.staff.clamp(1, staffCount);
    return direction.placement == Placement.above ? 1 : staffCount;
  }

  /// Lays the directions on one side of the staff out in rows.
  ///
  /// Marks only need a row of their own when they would otherwise run into
  /// each other. Giving every direction its own row — which is what stacking
  /// each one outwards from the last amounts to — walks a page of hairpins
  /// steadily down the page, so that the crescendo in the second measure and
  /// the one in the fifth sit at two different heights for no reason a reader
  /// can see. Here a direction takes the innermost row it fits in, and only
  /// a genuine overlap opens a new one.
  void _placeDirections({required bool above, required double edge}) {
    // From left to right. Of those at one place a hairpin comes last, since
    // it is the one that can be begun after the others: written before the
    // dynamic it grows from, it was given the place and the dynamic a line
    // of its own. The rest are in the order they were collected in, which
    // is the order they happen in.
    final leftToRight =
        [
          for (final (index, pending) in _pendingDirections.indexed)
            if ((pending.direction.placement == Placement.above) == above)
              (index, pending),
        ]..sort((a, b) {
          final byPlace = a.$2.x.compareTo(b.$2.x);
          if (byPlace != 0) return byPlace;
          final aIsHairpin = _isBareWedge(a.$2.direction);
          final bIsHairpin = _isBareWedge(b.$2.direction);
          if (aIsHairpin != bIsHairpin) return aIsHairpin ? 1 : -1;
          return a.$1.compareTo(b.$1);
        });
    final mine = [for (final (_, pending) in leftToRight) pending];
    if (mine.isEmpty) return;

    // Measured first, because a row's height is the tallest thing in it and
    // that has to be known before anything is drawn at its baseline. A dry
    // run of the drawing is the measure: a hairpin is as wide as it is drawn
    // on this system.
    final extents = [
      for (final pending in mine)
        _drawDirectionAt(
          pending.direction,
          pending.x,
          0,
          above: true,
          paint: false,
        ),
    ];

    final rowOf = List<int>.filled(mine.length, 0);
    final startX = [for (final pending in mine) pending.x];
    final endX = List<double>.filled(mine.length, 0);
    final rowRight = <double>[];
    final rowHeight = <double>[];
    for (var i = 0; i < mine.length; i++) {
      final extent = extents[i];
      var left = startX[i];
      // Words written at the end of the last measure of a system — a
      // "D.S. al Coda" over the final barline — start where they are written
      // and would run off the page, where they are cut short. They are moved
      // back until they end at the margin instead. That is the end of the
      // staff, except on a last system that stops short of it: words there
      // have the rest of the line to run into and stay where they are. And a
      // measure too long for the page takes its staff past the margin, where
      // what is written still belongs to the notes out there: brought back
      // inside, it is read against notes it has nothing to do with.
      final limit = math.max(rightMargin, systemWidth);
      if (left + extent.width > limit) {
        left = math.max(0, limit - extent.width);
      }
      final isHairpin = _isBareWedge(mine[i].direction);
      var row = 0;
      // Less a hair: a hairpin ends the gap before the note the next mark
      // is written at, and the sum of the two is not always that note's x
      // to the last digit.
      while (row < rowRight.length &&
          left < rowRight[row] + style.articulationGap - 0.001) {
        // A hairpin has no left edge of its own — it starts where it starts
        // being drawn — so one that runs into the dynamic it grows from is
        // moved along rather than pushed onto a line of its own. "f" and the
        // hairpin after it are one mark and belong on one line.
        if (isHairpin) {
          left = rowRight[row] + style.articulationGap;
          break;
        }
        row++;
      }
      if (row == rowRight.length) {
        rowRight.add(double.negativeInfinity);
        rowHeight.add(0);
      }
      startX[i] = left;
      rowOf[i] = row;
      // Begun later, a hairpin still ends where it is written to: it is the
      // shorter for it, down to the shortest one that is drawn.
      endX[i] = isHairpin
          ? math.max(mine[i].x + extent.width, left + _shortestHairpin)
          : left + extent.width;
      rowRight[row] = math.max(rowRight[row], endX[i]);
      rowHeight[row] = math.max(rowHeight[row], extent.height);
    }

    // Each row stands clear of the music actually under it, not of the
    // tallest thing anywhere in the system. A segno in the last measure was
    // being lifted by a trill in the second, which is what made these look as
    // though they were floating at random heights.
    //
    // Only above the staff: below it the lyrics run along one line the whole
    // width of the system, and anything under them has to clear them
    // everywhere they are.
    final rowEdge = List<double>.filled(rowHeight.length, edge);
    if (above) {
      final reach = List<double>.filled(rowHeight.length, double.infinity);
      for (var i = 0; i < mine.length; i++) {
        final row = rowOf[i];
        reach[row] = math.min(
          reach[row],
          drawn.reach(
            startX[i] - 0.2,
            endX[i] + 0.2,
            above: true,
            ignoreTuplets: false,
          ),
        );
      }
      for (var row = 0; row < rowEdge.length; row++) {
        if (!reach[row].isFinite) continue;
        // Clear of what is under it, and never nearer the staff than the gap
        // everything above it keeps.
        rowEdge[row] = math.min(
          reach[row] - style.articulationGap,
          geometry.lineY(geometry.lineCount) - style.lyricGap,
        );
      }
    } else {
      // The same below, except that it may never come up past [edge]: the
      // lyrics run along one line the whole width of the system and anything
      // under them has to clear them everywhere they are. Without this a
      // dynamic under a run of notes on ledger lines was pushed so far down
      // that it read as belonging to the staff underneath.
      final reach = List<double>.filled(
        rowHeight.length,
        double.negativeInfinity,
      );
      for (var i = 0; i < mine.length; i++) {
        final row = rowOf[i];
        reach[row] = math.max(
          reach[row],
          drawn.reach(
            startX[i] - 0.2,
            endX[i] + 0.2,
            above: false,
            ignoreTuplets: false,
          ),
        );
      }
      for (var row = 0; row < rowEdge.length; row++) {
        if (!reach[row].isFinite) continue;
        rowEdge[row] = math.max(
          math.min(reach[row] + style.articulationGap, edge),
          geometry.lineY(1) + style.lyricGap,
        );
      }
      // A line that runs on from the system before is drawn already, and it
      // is the one thing that is under [edge]: held to that, a dynamic under
      // the same notes was written through the line.
      for (var i = 0; i < mine.length; i++) {
        for (final element in _spansContinued) {
          final box = element.bounds;
          if (box.right < startX[i] - 0.2 || box.left > endX[i] + 0.2) {
            continue;
          }
          rowEdge[rowOf[i]] = math.max(
            rowEdge[rowOf[i]],
            box.bottom + style.articulationGap,
          );
        }
      }
    }

    final baselines = <double>[];
    var cursor = rowEdge.first;
    for (var row = 0; row < rowHeight.length; row++) {
      // Outside whatever the row before it took, and outside its own music.
      cursor = above
          ? math.min(cursor, rowEdge[row])
          : math.max(cursor, rowEdge[row]);
      baselines.add(cursor);
      // The row's own height, and then air, so that two rows read as two lines
      // of marks rather than as one block.
      cursor += (above ? -1 : 1) * (rowHeight[row] + style.directionGap);
    }

    for (var i = 0; i < mine.length; i++) {
      _drawDirectionAt(
        mine[i].direction,
        startX[i],
        baselines[rowOf[i]],
        above: above,
      );
    }
  }

  /// Whether a direction is nothing but a hairpin, and so has no left edge of
  /// its own that has to stay where it is.
  bool _isBareWedge(Direction direction) =>
      direction.types.isNotEmpty &&
      direction.types.every((type) => type is WedgeDirection);

  /// Draws one direction with its near edge at [y], and reports how much
  /// vertical room it took.
  ///
  /// Placing by the edge of the drawn shape rather than by a baseline is what
  /// keeps a dynamic from creeping into the verse above it: glyphs differ
  /// wildly in how far they reach from their origin, and only the font knows
  /// by how much.
  ({double width, double height}) _drawDirectionAt(
    Direction direction,
    double x,
    double y, {
    required bool above,
    bool paint = true,
  }) {
    var used = 0.0;
    // One direction can say several things at once — a segno and a coda, a
    // tempo and the words for it. They are printed in a row, so each moves the
    // next along rather than being stacked on the same spot.
    var cursorX = x;
    // Measuring and drawing are the same walk, so a dry run does the walk and
    // then puts back what it produced. Keeping a second copy of these sizes
    // only to measure them is how the two drift apart.
    final elementMark = drawn.length;

    double glyphHeight(SmuflGlyph glyph) =>
        metrics.glyphTop(glyph) - metrics.glyphBottom(glyph);

    // Everything in one direction stands on one line. A tempo mark is a note
    // and the words beside it, and the note is three times their height:
    // placed each by the block it occupies, the words float above the head of
    // the note they belong to. So the foot of the row is worked out first and
    // both are set on it — glyphs by their bottom edge, text by its baseline.
    var rowHeight = 0.0;
    for (final type in direction.types) {
      rowHeight = math.max(rowHeight, switch (type) {
        DynamicsDirection() => style.textFontSize,
        MetronomeDirection() =>
          [type.beatUnit, ?type.secondBeatUnit]
                  .map(
                    (unit) => glyphHeight(NotationGlyphs.metronomeNote(unit)),
                  )
                  .reduce(math.max) *
              _markScale,
        RehearsalDirection() => style.textFontSize * 1.2,
        SegnoDirection() => glyphHeight(NotationGlyphs.segno) * _markScale,
        CodaDirection() => glyphHeight(NotationGlyphs.coda) * _markScale,
        OctaveShiftDirection(:final size) =>
          glyphHeight(NotationGlyphs.octaveFigure(size)) * _markScale,
        _ => style.textFontSize,
      });
    }
    final rowBottom = above ? y : y + rowHeight;

    /// The y a glyph's origin needs so that it stands on the row's foot.
    double glyphOrigin(SmuflGlyph glyph, [double scale = 1]) =>
        rowBottom + metrics.glyphBottom(glyph) * scale;

    /// The baseline of a line of text in the row, which is the same foot.
    double textBaseline(double fontSize) => rowBottom;

    for (final type in direction.types) {
      switch (type) {
        case final DynamicsDirection dynamics:
          var cursor = cursorX;
          for (final mark in dynamics.marks) {
            final glyph = NotationGlyphs.dynamicMark(mark);
            drawn.add(
              GlyphElement(
                glyph: glyph,
                origin: Offset(cursor, glyphOrigin(glyph)),
                role: ElementRole.dynamics,
                size: metrics.glyphSize(glyph),
                aboveOrigin: metrics.glyphTop(glyph),
                source: direction,
                owner: direction,
              ),
            );
            cursor += metrics.advanceWidth(glyph);
            used = math.max(used, glyphHeight(glyph) + 0.4);
          }
          // A dynamic the format has no name for, and the font no sign: it
          // is given as text, and written in the slanted letters of one.
          final inWords = dynamics.otherText?.trim() ?? '';
          if (inWords.isNotEmpty) {
            final size = metrics.measureText(
              inWords,
              fontSize: style.textFontSize,
              italic: true,
              bold: true,
            );
            drawn.add(
              TextElement(
                text: inWords,
                origin: Offset(cursor, textBaseline(style.textFontSize)),
                fontSize: style.textFontSize,
                italic: true,
                bold: true,
                role: ElementRole.dynamics,
                measuredWidth: size.width,
                source: direction,
                owner: direction,
              ),
            );
            cursor += size.width;
            used = math.max(used, style.textFontSize * 1.3);
          }
          cursorX = cursor + style.articulationGap;
        case final WordsDirection words:
          final italic = words.fontStyle == 'italic';
          final bold = words.fontWeight == 'bold';
          // Split so that a sharp or a flat in the words — "B♭ Clarinet",
          // "in E♭" — comes from the music font instead of the empty box a
          // text face draws for it.
          final pieces = metrics.splitSigns(
            words.text,
            fontSize: style.textFontSize,
            italic: italic,
            bold: bold,
          );
          for (final piece in pieces) {
            final sign = piece.glyph;
            drawn.add(
              sign == null
                  ? TextElement(
                      text: piece.text!,
                      origin: Offset(cursorX, textBaseline(style.textFontSize)),
                      fontSize: style.textFontSize,
                      italic: italic,
                      bold: bold,
                      role: ElementRole.text,
                      measuredWidth: piece.width,
                      source: direction,
                      owner: direction,
                    )
                  : GlyphElement(
                      glyph: sign,
                      origin: Offset(
                        cursorX,
                        textBaseline(style.textFontSize) -
                            style.textFontSize * 0.28,
                      ),
                      role: ElementRole.text,
                      scale: piece.scale,
                      size: metrics.glyphSize(sign) * piece.scale,
                      aboveOrigin: metrics.glyphTop(sign) * piece.scale,
                      source: direction,
                      owner: direction,
                    ),
            );
            cursorX += piece.width;
          }
          used = math.max(used, style.textFontSize * 1.3);
          cursorX += style.articulationGap;
        case final MetronomeDirection metronome:
          void write(String text) {
            final size = metrics.measureText(
              text,
              fontSize: style.textFontSize,
              bold: true,
            );
            drawn.add(
              TextElement(
                text: text,
                origin: Offset(cursorX, textBaseline(style.textFontSize)),
                fontSize: style.textFontSize,
                bold: true,
                role: ElementRole.text,
                measuredWidth: size.width,
                source: direction,
                owner: direction,
              ),
            );
            used = math.max(used, style.textFontSize * 1.3);
            cursorX += size.width;
          }

          void drawBeatUnit(NoteType unit, {required int dots}) {
            // The beat is a note, drawn from the music font. Written as the
            // character U+2669 it comes out at the size of a letter, and on
            // most machines it does not come out at all.
            final beat = NotationGlyphs.metronomeNote(unit);
            final beatY = glyphOrigin(beat, _markScale);
            drawn.add(
              GlyphElement(
                glyph: beat,
                origin: Offset(cursorX, beatY),
                role: ElementRole.text,
                scale: _markScale,
                size: metrics.glyphSize(beat) * _markScale,
                aboveOrigin: metrics.glyphTop(beat) * _markScale,
                source: direction,
                owner: direction,
              ),
            );
            cursorX += metrics.advanceWidth(beat) * _markScale;
            used = math.max(used, glyphHeight(beat) * _markScale + 0.4);

            // A dot belongs to the notehead: beside it and at its height, as
            // on a note in the staff. The note of a tempo mark is drawn with
            // its head on the glyph's own origin, so that is the dot's
            // height too. Lifted from there it ends up beside the stem,
            // where it reads as a speck of dirt rather than as half as long
            // again.
            if (dots > 0) cursorX += style.dotGap * _markScale;
            for (var i = 0; i < dots; i++) {
              const dot = NotationGlyphs.metronomeDot;
              drawn.add(
                GlyphElement(
                  glyph: dot,
                  origin: Offset(cursorX, beatY),
                  role: ElementRole.text,
                  scale: _markScale,
                  size: metrics.glyphSize(dot) * _markScale,
                  aboveOrigin: metrics.glyphTop(dot) * _markScale,
                  source: direction,
                  owner: direction,
                ),
              );
              cursorX +=
                  metrics.advanceWidth(dot) * _markScale +
                  style.dotSpacing * _markScale;
            }
          }

          if (metronome.parentheses) write('(');
          drawBeatUnit(metronome.beatUnit, dots: metronome.beatUnitDots);
          // What the beat is equal to: so many of them in a minute, or the
          // note of the tempo before, where the beat changes and the pulse
          // does not.
          final secondBeatUnit = metronome.secondBeatUnit;
          if (secondBeatUnit != null) {
            write(' = ');
            drawBeatUnit(secondBeatUnit, dots: metronome.secondBeatUnitDots);
          } else if (metronome.perMinute != null) {
            write(' = ${metronome.perMinute!.round()}');
          } else if (metronome.perMinuteText != null) {
            // A tempo that is no plain number, "c. 120" or "132-144", as
            // the file has it.
            write(' = ${metronome.perMinuteText}');
          }
          if (metronome.parentheses) write(')');
          cursorX += style.articulationGap;
        case final RehearsalDirection rehearsal:
          final fontSize = style.textFontSize * 1.2;
          final size = metrics.measureText(
            rehearsal.text,
            fontSize: fontSize,
            bold: true,
          );
          drawn.add(
            TextElement(
              text: rehearsal.text,
              origin: Offset(cursorX, textBaseline(fontSize)),
              fontSize: fontSize,
              bold: true,
              role: ElementRole.text,
              measuredWidth: size.width,
              source: direction,
              owner: direction,
            ),
          );
          used = math.max(used, fontSize * 1.4);
          cursorX += size.width + style.articulationGap;
        case final WedgeDirection wedge:
          // The end of a hairpin has nothing of its own to print: the
          // hairpin was drawn to it from where it began. And it begins after
          // what its direction says before it, the "cresc." it is the
          // length of.
          final span = directionSpans.openedBy(direction, wedge);
          if (span == null) break;
          cursorX = _drawHairpin(
            span,
            cursorX,
            above ? y - 0.9 : y + 0.9,
            continued: false,
          );
          used = math.max(used, 2.0);
        case SegnoDirection():
        case CodaDirection():
          final glyph = type is SegnoDirection
              ? NotationGlyphs.segno
              : NotationGlyphs.coda;
          drawn.add(
            GlyphElement(
              glyph: glyph,
              origin: Offset(cursorX, glyphOrigin(glyph, _markScale)),
              role: ElementRole.text,
              scale: _markScale,
              size: metrics.glyphSize(glyph) * _markScale,
              aboveOrigin: metrics.glyphTop(glyph) * _markScale,
              source: direction,
              owner: direction,
            ),
          );
          used = math.max(used, glyphHeight(glyph) * _markScale + 0.4);
          cursorX +=
              metrics.advanceWidth(glyph) * _markScale + style.articulationGap;
        case final OctaveShiftDirection shift:
          // The stop of a line has nothing of its own to print: the line was
          // drawn to it from where it began.
          final span = directionSpans.openedBy(direction, shift);
          if (span == null) break;
          cursorX = _drawOctaveLine(
            span,
            cursorX,
            rowBottom,
            above: above,
            continued: false,
          );
          used = math.max(
            used,
            glyphHeight(NotationGlyphs.octaveFigure(shift.size)) * _markScale +
                0.4,
          );
        case final BracketDirection bracket:
          final span = directionSpans.openedBy(direction, bracket);
          if (span == null) break;
          cursorX = _drawBracketLine(
            span,
            cursorX,
            rowBottom,
            continued: false,
          );
          used = math.max(used, style.textFontSize * 1.3);
        default:
          break;
      }
    }
    if (!paint) drawn.takeBackAfter(elementMark);
    return (width: cursorX - x, height: used);
  }

  // ------------------------------------------------------- lines along staff

  /// Where the line of [span] stops on this system: at its own end, or at the
  /// edge of the page when it carries on onto the next system.
  ({double x, bool isItsEnd}) _lineEndOf(DirectionSpan span) {
    final last = span.endMeasure;
    StaffMeasure? ending;
    for (final entry in _entries) {
      if (entry.slot.index == last) ending = entry;
    }
    if (ending == null) return (x: systemWidth, isItsEnd: false);

    final slot = ending.slot;
    final before = span.endPosition;
    if (before == null) return (x: slot.musicRight, isItsEnd: true);

    // Stopped in the middle of a measure, it ends just past the last note
    // under it — and short of the first note that is not, which would
    // otherwise look as though it were under it too.
    double? lastUnder;
    double? firstPast;
    for (final column in slot.columnPositions.entries) {
      if (column.key < before) {
        lastUnder = math.max(lastUnder ?? column.value, column.value);
      } else {
        firstPast = math.min(firstPast ?? column.value, column.value);
      }
    }
    if (firstPast == null) return (x: slot.musicRight, isItsEnd: true);
    if (lastUnder == null) return (x: slot.musicLeft, isItsEnd: true);
    final pastNote =
        lastUnder +
        metrics.advanceWidth(NotationGlyphs.notehead(NoteType.quarter)) +
        style.articulationGap;
    return (
      x: math.min(pastNote, firstPast - style.articulationGap),
      isItsEnd: true,
    );
  }

  /// How long the dashes of a line along the staff are, and the white between
  /// them, in staff spaces.
  static const double _lineDash = 0.6;
  static const double _lineDashGap = 0.45;

  /// Draws the sign of an 8va line at [x] and the line from there to where it
  /// stops, standing on [rowBottom], and returns the x it reaches.
  ///
  /// The line runs level with the top of the figure when it is over the
  /// staff and with its foot when it is under it, and is hooked towards the
  /// staff where it ends: that is the side the notes it applies to are on.
  /// One arriving from the system before is [continued]: it is given the bare
  /// figure in place of the whole sign, which was printed where it began.
  double _drawOctaveLine(
    DirectionSpan span,
    double x,
    double rowBottom, {
    required bool above,
    required bool continued,
  }) {
    final shift = span.opening;
    if (shift is! OctaveShiftDirection) return x;
    final sign = continued
        ? NotationGlyphs.octaveFigure(shift.size)
        : NotationGlyphs.octaveSign(
            shift.size,
            writtenLow: shift.type == OctaveShiftType.down,
          );
    drawn.add(
      GlyphElement(
        glyph: sign,
        origin: Offset(x, rowBottom + metrics.glyphBottom(sign) * _markScale),
        role: ElementRole.octaveLine,
        scale: _markScale,
        size: metrics.glyphSize(sign) * _markScale,
        aboveOrigin: metrics.glyphTop(sign) * _markScale,
        source: span.start,
        owner: span.start,
      ),
    );
    final signRight = x + metrics.advanceWidth(sign) * _markScale;

    final thickness = style.lines.octaveLineThickness;
    final height =
        (metrics.glyphTop(sign) - metrics.glyphBottom(sign)) * _markScale;
    final lineY = above
        ? rowBottom - height + thickness / 2
        : rowBottom - thickness / 2;
    final from = signRight + style.articulationGap / 2;
    final end = _lineEndOf(span);
    if (end.x <= from) return signRight;

    drawn.add(
      LineElement(
        from: Offset(from, lineY),
        to: Offset(end.x, lineY),
        thickness: thickness,
        dashLength: _lineDash,
        gapLength: _lineDashGap,
        role: ElementRole.octaveLine,
        source: span.start,
        owner: span.start,
      ),
    );
    if (end.isItsEnd) {
      drawn.add(
        LineElement(
          from: Offset(end.x, lineY - thickness / 2),
          to: Offset(end.x, above ? rowBottom : rowBottom - height),
          thickness: thickness,
          role: ElementRole.octaveLine,
          source: span.start,
          owner: span.start,
        ),
      );
    }
    return end.x;
  }

  /// Draws the line of a bracket from [x] to where it stops, and returns the
  /// x it reaches.
  ///
  /// It runs half way up the words it follows, which stand on [rowBottom] —
  /// `C III` and then the line that says how long the barré is held — and is
  /// hooked at each end the way that end asked for. One arriving from the
  /// system before is [continued], and has no beginning here to hook.
  double _drawBracketLine(
    DirectionSpan span,
    double x,
    double rowBottom, {
    required bool continued,
  }) {
    final bracket = span.opening;
    if (bracket is! BracketDirection) return x;
    final end = _lineEndOf(span);
    if (end.x <= x) return x;

    final thickness = style.lines.tupletBracketThickness;
    final hook = style.textFontSize / 2;
    final lineY = rowBottom - hook;

    void stroke(Offset from, Offset to, {double? dash, double? gap}) =>
        drawn.add(
          LineElement(
            from: from,
            to: to,
            thickness: thickness,
            dashLength: dash,
            gapLength: gap,
            role: ElementRole.directionLine,
            source: span.start,
            owner: span.start,
          ),
        );

    // What the end of the line at [at] is finished with. [inwards] is the
    // way back along the line, which is where an arrowhead's barbs trail.
    void finish(LineEnd lineEnd, double at, {required double inwards}) {
      switch (lineEnd) {
        case LineEnd.none:
          break;
        case LineEnd.up:
          stroke(Offset(at, lineY), Offset(at, lineY - hook));
        case LineEnd.down:
          stroke(Offset(at, lineY), Offset(at, lineY + hook));
        case LineEnd.both:
          stroke(Offset(at, lineY - hook), Offset(at, lineY + hook));
        case LineEnd.arrow:
          stroke(
            Offset(at + inwards * hook, lineY - hook / 2),
            Offset(at, lineY),
          );
          stroke(
            Offset(at + inwards * hook, lineY + hook / 2),
            Offset(at, lineY),
          );
      }
    }

    switch (bracket.lineStyle) {
      case LineStyle.solid:
        stroke(Offset(x, lineY), Offset(end.x, lineY));
      case LineStyle.dashed:
        stroke(
          Offset(x, lineY),
          Offset(end.x, lineY),
          dash: _lineDash,
          gap: _lineDashGap,
        );
      case LineStyle.dotted:
        stroke(
          Offset(x, lineY),
          Offset(end.x, lineY),
          dash: thickness,
          gap: _lineDashGap,
        );
    }
    if (!continued) finish(bracket.lineEnd, x, inwards: 1);
    final closing = span.closing;
    if (end.isItsEnd && closing is BracketDirection) {
      finish(closing.lineEnd, end.x, inwards: -1);
    }
    return end.x;
  }

  /// Draws what reaches this system of the lines begun on an earlier one.
  ///
  /// Each is set clear of the music it passes over on this system, which need
  /// not be the height it ran at on the one before.
  void _drawSpansContinued() {
    if (_entries.isEmpty) return;
    final drawnBefore = drawn.length;
    final first = _entries.first.slot.index;
    final staffCount = math.max(1, _entries.first.context.staffCount);
    for (final span in directionSpans.all) {
      if (span.startMeasure >= first) continue;
      final last = span.endMeasure;
      if (last != null && last < first) continue;
      if (_staffPrinting(span.start, staffCount) != staffNumber) continue;
      // A hairpin nothing ever ends is drawn to the end of the system it
      // begins on and no further: it is a slip of the file, and not a
      // crescendo to the end of the piece.
      final isHairpin = span.opening is WedgeDirection;
      if (isHairpin && last == null) continue;

      final above = span.start.placement == Placement.above;
      final from = _continuedFromX;
      final to = isHairpin ? _hairpinEndOf(span).x : _lineEndOf(span).x;
      if (to <= from) continue;
      final reach = drawn.reach(from, to, above: above, ignoreTuplets: false);
      final height = switch (span.opening) {
        OctaveShiftDirection(:final size) =>
          (metrics.glyphTop(NotationGlyphs.octaveFigure(size)) -
                  metrics.glyphBottom(NotationGlyphs.octaveFigure(size))) *
              _markScale,
        WedgeDirection() => 2.0,
        _ => style.textFontSize,
      };
      // The near edge first, as a direction of this system is placed, and
      // then the foot of the row the line stands on.
      final edge = above
          ? math.min(
              reach - style.articulationGap,
              geometry.lineY(geometry.lineCount) - style.lyricGap,
            )
          : math.max(
              reach + style.articulationGap,
              geometry.lineY(1) + style.lyricGap,
            );
      final rowBottom = above ? edge : edge + height;
      switch (span.opening) {
        case OctaveShiftDirection():
          _drawOctaveLine(span, from, rowBottom, above: above, continued: true);
        case BracketDirection():
          _drawBracketLine(span, from, rowBottom, continued: true);
        case WedgeDirection():
          _drawHairpin(
            span,
            from,
            above ? edge - 0.9 : edge + 0.9,
            continued: true,
          );
        default:
          break;
      }
    }
    _spansContinued.addAll(drawn.skip(drawnBefore));
  }

  /// What is drawn of the lines that run on from the system before.
  final List<LayoutElement> _spansContinued = [];

  // ----------------------------------------------------------------- hairpins

  /// The shortest a hairpin is drawn, in staff spaces. Shorter than this its
  /// two lines are not told apart, and it reads as a dash.
  static const double _shortestHairpin = 2;

  /// How wide a hairpin opens when the file does not say, in tenths of a
  /// staff space.
  static const double _hairpinSpread = 15;

  /// Where the hairpin of [span] is written to stop on this system: at its
  /// own end, or at the edge of the page when it goes on on the next system
  /// or nothing ever ends it.
  ({double x, bool isItsEnd}) _hairpinEndOf(DirectionSpan span) {
    for (final entry in _entries) {
      if (entry.slot.index != span.endMeasure) continue;
      final before = span.endPosition;
      if (before == null) return (x: entry.slot.musicRight, isItsEnd: true);
      // It leads up to the note it ends at, and stops short of it: a
      // dynamic is as often as not written under that note.
      final note = entry.slot.columnPositions[before];
      return (
        x: note == null
            ? entry.slot.xFor(before)
            : note - style.articulationGap,
        isItsEnd: true,
      );
    }
    return (x: systemWidth, isItsEnd: span.endMeasure == null);
  }

  /// Draws the two lines of the hairpin of [span] from [x] to where it stops
  /// on this system, about the height [y], and returns the x it reaches.
  ///
  /// One arriving from the system before is [continued]. Where a hairpin is
  /// broken over two systems it is open on both sides of the break, so that
  /// neither half reads as a whole one: a crescendo goes on half open, and a
  /// diminuendo leaves off half closed.
  double _drawHairpin(
    DirectionSpan span,
    double x,
    double y, {
    required bool continued,
  }) {
    final wedge = span.opening;
    if (wedge is! WedgeDirection) return x;
    final end = _hairpinEndOf(span);
    final endX = math.max(end.x, x + _shortestHairpin);
    final growing = wedge.type == WedgeType.crescendo;
    // The open end says how wide it is: the start of a diminuendo, the end
    // of a crescendo. What a file gives for the point is to be ignored, and
    // there are programs that write nought there.
    final open = growing ? span.closing : wedge;
    final stated = open is WedgeDirection ? open.spread : null;
    final half = (stated == null || stated <= 0 ? _hairpinSpread : stated) / 20;
    final atLeft = growing ? (continued ? half / 2 : 0.0) : half;
    final atRight = growing ? half : (end.isItsEnd ? 0.0 : half / 2);
    for (final side in const [-1, 1]) {
      drawn.add(
        PolygonElement(
          points: [
            Offset(x, y + side * atLeft),
            Offset(endX, y + side * atRight),
          ],
          role: ElementRole.wedge,
          filled: false,
          thickness: style.lines.hairpinThickness,
          source: span.start,
        ),
      );
    }
    return endX;
  }
}

class _PendingDirection {
  _PendingDirection({
    required this.direction,
    required this.x,
  });

  final Direction direction;
  final double x;
}
