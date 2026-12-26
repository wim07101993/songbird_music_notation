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

  /// The lines along the staff of the part: its 8va lines and brackets.
  final DirectionSpans directionSpans;

  /// How wide the system is, and where the page ends: the same unless a
  /// measure too long for the page takes the staff past the margin.
  final double systemWidth;
  final double rightMargin;

  final List<_PendingDirection> _pendingDirections = [];

  /// Hairpins wait until every direction is placed, because one usually
  /// starts in a measure and stops in a later one.
  final List<_PendingWedge> _pendingWedges = [];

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
    _drawWedges();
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
    // measure holds them in: a hairpin may end where the next begins, and
    // its end has to come first. A sort alone does not keep that order.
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
        if (firstMoved != null) x = entry.slot.xFor(firstMoved.position);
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
    // From left to right, and for two at one place in the order they were
    // collected in, which is the order they happen in: the end of a hairpin
    // and the start of the next stand at one x, and drawn the other way
    // round the second is ended before it has begun.
    final leftToRight =
        [
          for (final (index, pending) in _pendingDirections.indexed)
            if ((pending.direction.placement == Placement.above) == above)
              (index, pending),
        ]..sort((a, b) {
          final byPlace = a.$2.x.compareTo(b.$2.x);
          return byPlace != 0 ? byPlace : a.$1.compareTo(b.$1);
        });
    final mine = [for (final (_, pending) in leftToRight) pending];
    if (mine.isEmpty) return;

    // Measured first, because a row's height is the tallest thing in it and
    // that has to be known before anything is drawn at its baseline.
    final extents = [
      for (var i = 0; i < mine.length; i++) _extentOfDirection(mine, i),
    ];

    final rowOf = List<int>.filled(mine.length, 0);
    final startX = [for (final pending in mine) pending.x];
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
      var row = 0;
      while (row < rowRight.length &&
          left < rowRight[row] + style.articulationGap) {
        // A hairpin has no left edge of its own — it starts where it starts
        // being drawn — so one that runs into the dynamic it grows from is
        // moved along rather than pushed onto a line of its own. "f" and the
        // hairpin after it are one mark and belong on one line.
        if (_isBareWedge(mine[i].direction)) {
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
      rowRight[row] = math.max(rowRight[row], left + extent.width);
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
            startX[i] + extents[i].width + 0.2,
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
            startX[i] + extents[i].width + 0.2,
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
          if (box.right < startX[i] - 0.2 ||
              box.left > startX[i] + extents[i].width + 0.2) {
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

  /// How much room the direction at [index] needs, without drawing it.
  ///
  /// A hairpin reaches as far as the stop that closes it, which is a later
  /// direction rather than anything this one carries, so it is looked up here.
  ({double width, double height}) _extentOfDirection(
    List<_PendingDirection> pending,
    int index,
  ) {
    final direction = pending[index].direction;
    final measured = _drawDirectionAt(
      direction,
      pending[index].x,
      0,
      above: true,
      paint: false,
    );
    var width = measured.width;
    for (final type in direction.types) {
      if (type is! WedgeDirection) continue;
      if (type.type == WedgeType.stop) continue;
      var end = systemWidth;
      for (var j = index + 1; j < pending.length; j++) {
        final closes = pending[j].direction.types.any(
          (other) => other is WedgeDirection && other.type == WedgeType.stop,
        );
        if (closes) {
          end = pending[j].x;
          break;
        }
      }
      width = math.max(width, end - pending[index].x);
    }
    return (width: width, height: measured.height);
  }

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
    final wedgeMark = _pendingWedges.length;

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
          glyphHeight(
                NotationGlyphs.metronomeNote(type.beatUnit),
              ) *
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
          // The beat is a note, drawn from the music font. Written as the
          // character U+2669 it comes out at the size of a letter, and on most
          // machines it does not come out at all.
          final beat = NotationGlyphs.metronomeNote(metronome.beatUnit);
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
          // its head on the glyph's own origin, so that is the dot's height
          // too. Lifted from there it ends up beside the stem, where it reads
          // as a speck of dirt rather than as half as long again.
          if (metronome.beatUnitDots > 0) cursorX += style.dotGap * _markScale;
          for (var i = 0; i < metronome.beatUnitDots; i++) {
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

          final text = metronome.perMinute == null
              ? ''
              : ' = ${metronome.perMinute!.round()}';
          if (text.isNotEmpty) {
            final size = metrics.measureText(
              text,
              fontSize: style.textFontSize,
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
          _pendingWedges.add(
            _PendingWedge(wedge, x, above ? y - 0.9 : y + 0.9, direction),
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
    if (!paint) {
      drawn.takeBackAfter(elementMark);
      _pendingWedges.removeRange(wedgeMark, _pendingWedges.length);
    }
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

      final above = span.start.placement == Placement.above;
      final from = _continuedFromX;
      final to = _lineEndOf(span).x;
      if (to <= from) continue;
      final reach = drawn.reach(from, to, above: above, ignoreTuplets: false);
      final height = switch (span.opening) {
        OctaveShiftDirection(:final size) =>
          (metrics.glyphTop(NotationGlyphs.octaveFigure(size)) -
                  metrics.glyphBottom(NotationGlyphs.octaveFigure(size))) *
              _markScale,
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
        default:
          break;
      }
    }
    _spansContinued.addAll(drawn.skip(drawnBefore));
  }

  /// What is drawn of the lines that run on from the system before.
  final List<LayoutElement> _spansContinued = [];

  /// Joins each hairpin's start to its stop and draws the pair of lines.
  void _drawWedges() {
    _PendingWedge? open;
    for (final pending in _pendingWedges) {
      switch (pending.wedge.type) {
        case WedgeType.crescendo:
        case WedgeType.diminuendo:
          open = pending;
        case WedgeType.stop:
          if (open == null) continue;
          _addWedge(open, pending.x);
          open = null;
        case WedgeType.wedgeContinue:
          break;
      }
    }
    if (open != null) _addWedge(open, systemWidth);
  }

  void _addWedge(_PendingWedge open, double endX) {
    if (endX <= open.x) return;
    final spread = (open.wedge.spread ?? 15) / 10;
    final growing = open.wedge.type == WedgeType.crescendo;
    final y = open.y;
    final left = growing
        ? [Offset(open.x, y), Offset(endX, y - spread / 2)]
        : [Offset(open.x, y - spread / 2), Offset(endX, y)];
    final right = growing
        ? [Offset(open.x, y), Offset(endX, y + spread / 2)]
        : [Offset(open.x, y + spread / 2), Offset(endX, y)];
    drawn
      ..add(
        PolygonElement(
          points: left,
          role: ElementRole.wedge,
          filled: false,
          thickness: style.lines.hairpinThickness,
          source: open.direction,
        ),
      )
      ..add(
        PolygonElement(
          points: right,
          role: ElementRole.wedge,
          filled: false,
          thickness: style.lines.hairpinThickness,
          source: open.direction,
        ),
      );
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

class _PendingWedge {
  _PendingWedge(
    this.wedge,
    this.x,
    this.y,
    this.direction,
  );

  final WedgeDirection wedge;
  final double x;
  final double y;
  final Direction direction;
}
