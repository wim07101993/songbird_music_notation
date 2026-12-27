import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:songbird_music_notation/src/layout/barline_metrics.dart';
import 'package:songbird_music_notation/src/layout/beams_across_staves.dart';
import 'package:songbird_music_notation/src/layout/engraving_style.dart';
import 'package:songbird_music_notation/src/layout/font_metrics.dart';
import 'package:songbird_music_notation/src/layout/glyphs.dart';
import 'package:songbird_music_notation/src/layout/layout_elements.dart';
import 'package:songbird_music_notation/src/layout/multi_measure_rests.dart';
import 'package:songbird_music_notation/src/layout/score_layout.dart';
import 'package:songbird_music_notation/src/layout/spacing.dart';
import 'package:songbird_music_notation/src/layout/staff_builder.dart';
import 'package:songbird_music_notation/src/layout/staff_measure.dart';
import 'package:songbird_score/songbird_score.dart';
import 'package:songbird_smufl/songbird_smufl.dart';

/// Turns a [Score] into a [ScoreLayout].
///
/// The work happens in three passes. First every measure is measured, across
/// all parts at once, so that the parts line up. Then the measures are packed
/// into systems that fit the page width and each system is justified. Only then
/// is each staff's content built, and the staves stacked using the space their
/// contents turned out to need.
class LayoutEngine {
  LayoutEngine({
    required SmuflFont font,
    EngravingStyle? style,
  }) : this._(font, (style ?? const EngravingStyle()).withFont(font));

  LayoutEngine._(
    this.font,
    this.style,
  ) : metrics = NotationMetrics(font: font, fonts: style.fonts);

  final SmuflFont font;

  /// The score's theme: its sizes, its colours and the faces its text is set
  /// in. Colours are not used here — they are chosen while painting, so that
  /// changing a palette does not mean engraving the score again.
  final EngravingStyle style;

  final NotationMetrics metrics;

  /// Lays [score] out to fit [width] staff spaces.
  ///
  /// [width] is the page width in staff spaces: at a staff space of 8 logical
  /// pixels, an 800-pixel viewport is 100 of them.
  ScoreLayout layout(Score score, {required double width}) =>
      layoutMeasured(measure(score), width: width);

  /// Works out everything about [score] that is the same on a page of any
  /// width: what each measure holds and how much room it needs.
  ///
  /// It holds for as long as the score is left as it is, and for this engine
  /// only, whose font and style it was measured in.
  MeasuredScore measure(Score score) {
    final spacing = SpacingEngine(style: style, metrics: metrics);
    final contextsByPart = [
      for (final part in score.parts) part.contextsPerMeasure(),
    ];
    // Built once for the whole score rather than once per staff per system,
    // which is the difference between a symphony laying out in a moment and
    // in a second.
    final spannerIndex = [for (final part in score.parts) SpannerIndex(part)];
    final directionSpans = [
      for (final part in score.parts) DirectionSpans(part),
    ];
    final multiMeasureRests = MultiMeasureRests(score);
    final measureCount = score.measureCount;

    MeasureSpacing planOf(int index) => spacing.planMeasure(
      score,
      index,
      [
        for (var p = 0; p < score.parts.length; p++)
          if (index < contextsByPart[p].length)
            contextsByPart[p][index]
          else
            MusicalContext(),
      ],
      directionSpans: directionSpans,
    );

    final plans = <MeasureSpacing>[];
    for (var index = 0; index < measureCount; index++) {
      // A measure under the multi-measure rest of the one before it is not
      // printed, and takes no room: the bar that stands for it has it all.
      if (multiMeasureRests.hides(index)) {
        plans.add(
          MeasureSpacing(
            index: index,
            columns: const [],
            leadingWidth: 0,
            headExtent: 0,
            trailingWidth: 0,
            barlineReserve: 0,
            naturalWidth: 0,
            hasClefChange: false,
            hasKeyChange: false,
            hasTimeChange: false,
          ),
        );
        continue;
      }
      final plan = planOf(index);
      final length = multiMeasureRests.lengthAt(index);
      if (length == null) {
        plans.add(plan);
        continue;
      }
      // The bar of a multi-measure rest is closed by the barline of the last
      // measure it stands for — the double bar before a new section, more
      // often than not — so that is the barline it keeps room for. And it is
      // given some length of its own: left the width of the one whole rest
      // the file wrote in it, there would be no bar to draw.
      final closing = planOf(index + length - 1).barlineReserve;
      final trailing = plan.trailingWidth - plan.barlineReserve + closing;
      plans.add(
        MeasureSpacing(
          index: index,
          columns: plan.columns,
          leadingWidth: plan.leadingWidth,
          headExtent: plan.headExtent,
          trailingWidth: trailing,
          barlineReserve: closing,
          naturalWidth: math.max(
            plan.naturalWidth - plan.trailingWidth + trailing,
            plan.leadingWidth + _multiMeasureRestWidth + closing,
          ),
          hasClefChange: plan.hasClefChange,
          hasKeyChange: plan.hasKeyChange,
          hasTimeChange: plan.hasTimeChange,
        ),
      );
    }

    return MeasuredScore._(
      score: score,
      measuredBy: this,
      measuresOfEachPart: [
        for (final part in score.parts) part.measures.length,
      ],
      contextsByPart: contextsByPart,
      spannerIndex: spannerIndex,
      directionSpans: directionSpans,
      multiMeasureRests: multiMeasureRests,
      plans: plans,
    );
  }

  /// Lays the score of [measured] out to fit [width] staff spaces: breaks it
  /// into systems, justifies them and draws their staves.
  ///
  /// This is what is left to do when only the width has changed, as it does
  /// with every frame of a window being resized. [measured] has to come from
  /// [measure] of this engine, and the score has to be as it was then: one
  /// that has another number of parts or of measures since is refused.
  ScoreLayout layoutMeasured(MeasuredScore measured, {required double width}) {
    if (!identical(measured._measuredBy, this)) {
      throw ArgumentError.value(
        measured,
        'measured',
        'was measured by another engine, in a font or a style of its own',
      );
    }
    if (!measured.scoreHasKeptItsMeasures) {
      throw StateError(
        'The score has gained or lost a part or a measure since it was '
        'measured. Measure it again.',
      );
    }
    final score = measured.score;
    if (score.parts.isEmpty) {
      return ScoreLayout(
        score: score,
        systems: const [],
        headerElements: const [],
        size: Size(width, style.pageMargin * 2),
        staffSpace: 1,
      );
    }

    final spacing = SpacingEngine(style: style, metrics: metrics);
    final contextsByPart = measured._contextsByPart;
    final spannerIndex = measured._spannerIndex;
    final directionSpans = measured._directionSpans;
    final multiMeasureRests = measured._multiMeasureRests;
    final plans = measured._plans;

    final headerElements = _buildHeader(score, width);
    final headerHeight = _extentOf(headerElements);

    final indent = _partNameWidth(score);
    final left = style.pageMargin + indent;
    final available = math.max(width - left - style.pageMargin, 8.0);

    final breaks = _breakIntoSystems(
      score: score,
      plans: plans,
      contextsByPart: contextsByPart,
      spacing: spacing,
      multiMeasureRests: multiMeasureRests,
      available: available,
    );

    final systems = <SystemLayout>[];
    // The parts an earlier system has already named in full.
    final namedParts = Set<Part>.identity();
    // The side each slur and tie that is broken over two systems was bowed
    // to on the first of them.
    final bowedAboveWhereBegun = Map<Spanner, bool>.identity();
    var y = style.pageMargin + headerHeight;

    for (var systemIndex = 0; systemIndex < breaks.length; systemIndex++) {
      final range = breaks[systemIndex];
      final system = _buildSystem(
        score: score,
        systemIndex: systemIndex,
        range: range,
        plans: plans,
        contextsByPart: contextsByPart,
        spacing: spacing,
        spannerIndex: spannerIndex,
        directionSpans: directionSpans,
        multiMeasureRests: multiMeasureRests,
        left: left,
        width: available,
        top: y,
        namedParts: namedParts,
        bowedAboveWhereBegun: bowedAboveWhereBegun,
      );
      systems.add(system);
      namedParts.addAll(system.staves.map((staff) => staff.part));
      y = system.top + system.height + style.systemDistance;
    }

    return ScoreLayout(
      score: score,
      systems: systems,
      headerElements: headerElements,
      // Less the room that was left after the last system for one more,
      // where there is a system at all.
      size: Size(
        width,
        (systems.isEmpty ? y : y - style.systemDistance) + style.pageMargin,
      ),
      staffSpace: 1,
    );
  }

  /// How long the bar of a multi-measure rest is before anything stretches
  /// it, in staff spaces: long enough to be read as a bar and not as a mark.
  static const double _multiMeasureRestWidth = 10;

  // --------------------------------------------------------- system breaks

  /// Packs measures into systems that fit [available].
  ///
  /// Greedy fitting is what a reader expects — measures fill the line and the
  /// next one starts a new system — and unlike a global optimisation it keeps
  /// earlier lines stable while later ones are edited.
  List<_SystemRange> _breakIntoSystems({
    required Score score,
    required List<MeasureSpacing> plans,
    required List<List<MusicalContext>> contextsByPart,
    required SpacingEngine spacing,
    required MultiMeasureRests multiMeasureRests,
    required double available,
  }) {
    final ranges = <_SystemRange>[];
    var start = 0;
    var used = 0.0;
    var startFurniture = 0.0;
    // How many measures of the system being filled are printed: the ones
    // under a multi-measure rest are counted with the bar that stands for
    // them, which is one measure to the eye.
    var printed = 0;

    for (var index = 0; index < plans.length; index++) {
      final plan = plans[index];
      final furniture = index == start
          ? _systemStartWidth(score, index, contextsByPart, spacing)
          : 0.0;

      // A measure may ask for a new system, and the request is honoured as
      // long as it does not produce an empty one.
      final forcedBreak =
          style.honourSystemBreaks &&
          index > start &&
          score.parts.any((part) {
            if (index >= part.measures.length) return false;
            final hint = part.measures[index].printHint;
            // A measure that begins a page begins a system on it.
            return hint != null && (hint.newSystem || hint.newPage);
          });

      // A fixed count breaks where it says to, full system or not, because a
      // reader following four-measure phrases wants each line to hold one.
      final perSystem = style.measuresPerSystem;
      final countedOut =
          perSystem != null && perSystem > 0 && printed >= perSystem;

      final width = _measureWidth(plan, furniture);
      // Never in front of a measure that is not printed: it belongs to the
      // multi-measure rest before it, and a system cannot begin with nothing.
      if (index > start &&
          !multiMeasureRests.hides(index) &&
          (forcedBreak || countedOut || used + width > available)) {
        ranges.add(
          _SystemRange(start: start, end: index - 1, furniture: startFurniture),
        );
        start = index;
        startFurniture = _systemStartWidth(
          score,
          index,
          contextsByPart,
          spacing,
        );
        used = _measureWidth(plan, startFurniture);
        printed = 1;
        continue;
      }

      if (index == start) startFurniture = furniture;
      used += width;
      if (!multiMeasureRests.hides(index)) printed++;
    }

    if (start < plans.length) {
      ranges.add(
        _SystemRange(
          start: start,
          end: plans.length - 1,
          furniture: startFurniture,
        ),
      );
    }
    if (!style.hideEmptyParts) return ranges;
    // The head of a system is only as wide as the clefs and keys of the parts
    // that are in it. Which those are is not known before the system has its
    // last measure, so the lines were broken with room for every part, which
    // is never too little; kept at that, the notes of a line of strings began
    // where the seven sharps of a clarinet that is not there would have ended.
    return [
      for (final range in ranges)
        _SystemRange(
          start: range.start,
          end: range.end,
          furniture: _systemStartWidth(
            score,
            range.start,
            contextsByPart,
            spacing,
            shown: _partsShownIn(score, range),
          ),
        ),
    ];
  }

  /// How wide a measure ends up, given the clef and key printed before it at
  /// the start of a system.
  ///
  /// The furniture is not part of the measure's own natural width, and it does
  /// not replace the leading space the measure already asked for — it widens
  /// the measure by whatever more it needs. Counting it any other way lets a
  /// system overflow the page.
  double _measureWidth(MeasureSpacing plan, double furniture) =>
      plan.naturalWidth +
      math.max(0, furniture + plan.headExtent - plan.leadingWidth);

  /// How much room the clef, key and time signature need at the start of a
  /// system beginning with measure [index]: those of the parts [shown] in it,
  /// or of every part when that is not said.
  double _systemStartWidth(
    Score score,
    int index,
    List<List<MusicalContext>> contextsByPart,
    SpacingEngine spacing, {
    Set<Part>? shown,
  }) {
    var widest = 0.0;
    // A system can begin on a measure that opens with a repeat, which stands
    // between the clef and key reprinted there and the first notes. Left out
    // of the reservation, those notes were placed over it.
    var barline = 0.0;
    for (final part in score.parts) {
      if (shown != null && !shown.contains(part)) continue;
      if (index >= part.measures.length) continue;
      final left = part.measures[index].leftBarline;
      if (left == null || BarlineMetrics.isPlain(left)) continue;
      barline = math.max(
        barline,
        BarlineMetrics.of(left, style, metrics).width,
      );
    }

    for (var p = 0; p < score.parts.length; p++) {
      if (shown != null && !shown.contains(score.parts[p])) continue;
      final contexts = contextsByPart[p];
      if (index >= contexts.length) continue;
      final context = contexts[index];
      for (var staff = 1; staff <= context.staffCount; staff++) {
        final clef = context.clefFor(staff);
        var width =
            style.measureFurnitureGap +
            metrics.advanceWidth(NotationGlyphs.clef(clef)) +
            style.clefGap +
            spacing.keySignatureWidth(context.keyFor(staff));
        final showsTime =
            context.printTime &&
            (index == 0 ||
                (index < score.parts[p].measures.length &&
                    score.parts[p].measures[index].attributesOrNull?.time !=
                        null));
        if (showsTime) {
          width += spacing.timeSignatureWidth(context.time) + style.timeGap;
        }
        widest = math.max(widest, width);
      }
    }
    if (widest == 0) return 0;
    return barline == 0 ? widest : widest + barline + style.measureLeftPadding;
  }

  /// Where the right edge of a brace sits, just clear of the system's line.
  static const double _braceEdge = -0.35;

  /// How far left of the music a group bracket goes.
  ///
  /// Hard against whatever it has to clear: the line down the left of the
  /// system when there is nothing between them, the widest brace when there
  /// is. A bracket standing off from the system's own line leaves a channel of
  /// white where engraved music has the two touching.
  double _bracketLane(List<StaffLayout> staves) =>
      -_bracketRightEdge(_widestBrace(staves)) +
      style.lines.bracketThickness / 2;

  /// The white a bracket keeps between itself and whatever is to its right —
  /// the system's own line, or a brace. Enough to read as two marks rather
  /// than one, and not enough to be a channel.
  static const double _bracketGap = 0.45;

  /// The right edge of a bracket outside a brace of [widestBrace] spaces, or
  /// outside nothing.
  double _bracketRightEdge(double widestBrace) =>
      (widestBrace > 0 ? _braceEdge - widestBrace : 0) - _bracketGap;

  /// How wide the widest brace in [staves] comes out.
  double _widestBrace(List<StaffLayout> staves) {
    var widest = 0.0;
    var index = 0;
    while (index < staves.length) {
      final part = staves[index].part;
      var last = index;
      while (last + 1 < staves.length &&
          identical(staves[last + 1].part, part)) {
        last++;
      }
      if (last > index) {
        final span =
            staves[last].pageTop +
            staves[last].geometry.height -
            staves[index].pageTop;
        widest = math.max(widest, _braceWidth(span));
      }
      index = last + 1;
    }
    return widest;
  }

  /// How wide the brace glyph comes out when stretched over [span].
  double _braceWidth(double span) {
    const glyph = NotationGlyphs.brace;
    final natural = metrics.glyphTop(glyph) - metrics.glyphBottom(glyph);
    if (natural <= 0) return 0;
    return metrics.glyphRight(glyph) *
        _braceWidening(math.max(span, 1.0) / natural);
  }

  /// A brace spanning [topY] to [bottomY], with its right edge at [at].
  ///
  /// The font draws a brace four staff spaces tall — the height of one staff —
  /// so it is scaled to whatever the span turns out to be. A grand staff is
  /// about three times that, and a brace scaled with it widens as an engraved
  /// one does.
  GlyphElement _brace(
    double topY,
    double bottomY, {
    required double at,
    Object? source,
  }) {
    const glyph = NotationGlyphs.brace;
    final span = math.max(bottomY - topY, 1.0);
    final natural = metrics.glyphTop(glyph) - metrics.glyphBottom(glyph);
    final tall = natural <= 0 ? 1.0 : span / natural;
    final wide = _braceWidening(tall);
    return GlyphElement(
      glyph: glyph,
      origin: Offset(
        at - metrics.glyphRight(glyph) * wide,
        bottomY + metrics.glyphBottom(glyph) * tall,
      ),
      role: ElementRole.bracket,
      scale: wide,
      scaleY: tall,
      // As wide as the stroke ends up and as tall as the staves it spans,
      // hanging from the top of that span.
      size: Size(metrics.glyphRight(glyph) * wide, span),
      aboveOrigin: metrics.glyphTop(glyph) * tall,
      source: source,
    );
  }

  /// How much wider a brace gets as it gets taller.
  ///
  /// Far less than it gets taller. The font draws one the height of a single
  /// staff; stretched evenly to a grand staff it comes out over a staff space
  /// wide, which is thicker than a barline and heavier than the music beside
  /// it. An engraved brace thickens slowly and then stops, which the square
  /// root and the ceiling between them describe well enough.
  double _braceWidening(double tall) => math.min(math.sqrt(tall), 2.0);

  // ---------------------------------------------------------------- system

  SystemLayout _buildSystem({
    required Score score,
    required int systemIndex,
    required _SystemRange range,
    required List<MeasureSpacing> plans,
    required List<List<MusicalContext>> contextsByPart,
    required SpacingEngine spacing,
    required List<SpannerIndex> spannerIndex,
    required List<DirectionSpans> directionSpans,
    required MultiMeasureRests multiMeasureRests,
    required double left,
    required double width,
    required double top,
    required Set<Part> namedParts,
    required Map<Spanner, bool> bowedAboveWhereBegun,
  }) {
    // Lay the measures out at their natural widths, then share out whatever is
    // left over so the system reaches the right margin.
    final included = [for (var i = range.start; i <= range.end; i++) plans[i]];
    var natural = 0.0;
    var flexible = 0.0;
    for (final plan in included) {
      final extra = plan.index == range.start ? range.furniture : 0.0;
      natural += _measureWidth(plan, extra);
      flexible += plan.flexibleWidth;
    }
    final surplus = width - natural;
    // A line of whole rests has nothing that can stretch — a measure of one
    // column has no space between columns to grow — so justification had
    // nothing to work with and the line stopped short of the margin with the
    // barlines bunched at the left. The surplus is shared out between the
    // measures instead, which widens the bars and leaves a centred measure
    // rest in the middle of its own.
    final rigid = flexible <= 0.001 && surplus > 0 && included.isNotEmpty;
    // The last system of a score is left ragged rather than stretched across
    // the page, which is what engravers do — unless it is nearly full, in
    // which case stretching it to the margin looks deliberate and leaving a
    // sliver of white does not.
    final isLast = range.end == plans.length - 1;
    final nearlyFull = natural >= width * _lastSystemFillThreshold;
    // And no line is stretched to a margin that is not there: a page
    // without an end, which is what a view in a scrolling row is given, has
    // every system at the width it wants.
    final justify = (!isLast || nearlyFull) && surplus > 0 && surplus.isFinite;
    // Not both ways at once: a line taken as rigid for the little it has to
    // stretch may still have a rounding residue of it, and stretched as well
    // as padded it is given the surplus twice and runs past the margin.
    final stretch = justify && !rigid ? surplus / flexible : 0.0;
    // Between the measures that are printed. One under a multi-measure rest
    // has no width to add to.
    final printed = included
        .where((plan) => !multiMeasureRests.hides(plan.index))
        .length;
    final padding = justify && rigid ? surplus / printed : 0.0;

    final slots = <MeasureSlot>[];
    var x = 0.0;
    for (final plan in included) {
      final furniture = plan.index == range.start ? range.furniture : 0.0;
      // Whatever reaches left of the first note has to clear the clef and key
      // reprinted in front of it, not start where they end.
      final leading = math.max(plan.leadingWidth, furniture + plan.headExtent);
      final grown = plan.flexibleWidth * (1 + stretch);
      final measureWidth = multiMeasureRests.hides(plan.index)
          ? 0.0
          : leading + grown + plan.trailingWidth + padding;

      final positions = <Fraction, double>{};
      final scale = plan.flexibleWidth > 0 ? grown / plan.flexibleWidth : 1.0;
      for (final column in plan.columns) {
        positions[column.position] = x + leading + column.x * scale;
      }

      slots.add(
        MeasureSlot(
          index: plan.index,
          left: x,
          width: measureWidth,
          musicLeft: x + leading,
          musicRight: x + measureWidth - plan.barlineReserve,
          columnPositions: positions,
          openingBarlineRight: plan.index == range.start
              ? x + leading - plan.headExtent - style.measureLeftPadding
              : null,
          duration:
              [
                for (final part in score.parts)
                  if (plan.index < part.measures.length)
                    part.measures[plan.index].writtenDuration,
              ].fold<Fraction>(
                Fraction.zero,
                (longest, written) => written > longest ? written : longest,
              ),
        ),
      );
      x += measureWidth;
    }

    final shown = _partsShownIn(score, range);
    final built = <_BuiltStaff>[];
    for (var p = 0; p < score.parts.length; p++) {
      final part = score.parts[p];
      if (!shown.contains(part)) continue;
      final contexts = contextsByPart[p];
      final staffCount = range.start < contexts.length
          ? contexts[range.start].staffCount
          : 1;
      for (var staff = 1; staff <= staffCount; staff++) {
        final entries = <StaffMeasure>[];
        for (var i = range.start; i <= range.end; i++) {
          if (i >= part.measures.length) continue;
          entries.add(
            StaffMeasure(
              measure: part.measures[i],
              staff: staff,
              slot: slots[i - range.start],
              context: i < contexts.length ? contexts[i] : MusicalContext(),
              isSystemStart: i == range.start,
              isSystemEnd: i == range.end,
            ),
          );
        }
        final details = range.start < contexts.length
            ? contexts[range.start].detailsFor(staff)
            : const StaffDetails();
        built.add(
          _BuiltStaff(
            partIndex: p,
            staffNumber: staff,
            measures: entries,
            lineCount: details.staffLines,
          ),
        );
      }
    }

    // Build every staff, then stack them by how much room they turned out to
    // need.
    //
    // The staves of an instrument that a beam or a slur joins are then built
    // again, each told where the others ended up. A staff is engraved on its
    // own, and how long a stem from the left hand to a beam shared with the
    // right has to be depends on how far apart the two were put, as does
    // where a slur from the one meets its note on the other. Drawn without
    // knowing, the marks, the slurs and the dynamics of such a staff were
    // written through the beams between the two.
    //
    // What a staff then writes clear of those beams may ask for more room
    // between the staves, which moves the beams. So it is done again until
    // the staves stay where they were, and after the last time they are left
    // where they were built for, whatever they ask.
    //
    // For each staff but the first, the distance from the staff above it.
    var gaps = <double>[];
    var joinedParts = <int>{};
    for (var pass = 0; pass < _mostBuildsOfAStaff; pass++) {
      // How far the lines of each staff are below those of the first.
      final below = <double>[];
      if (pass > 0) {
        var cursor = 0.0;
        for (var i = 0; i < built.length; i++) {
          cursor += gaps[i];
          below.add(cursor);
          cursor += built[i].layout.geometry.height;
        }
      }
      final beams = pass == 0
          ? const <List<LayoutElement>>[]
          : _beamsAcrossStaves(
              score: score,
              range: range,
              built: built,
              below: below,
            );

      final rebuilt = <int, StaffContentBuilder>{};
      for (var i = 0; i < built.length; i++) {
        final staff = built[i];
        if (pass > 0 && !joinedParts.contains(staff.partIndex)) continue;
        rebuilt[i] = StaffContentBuilder(
          part: score.parts[staff.partIndex],
          staffNumber: staff.staffNumber,
          style: style,
          metrics: metrics,
          spacing: spacing,
          systemWidth: x,
          rightMargin: width,
          lineCount: staff.lineCount,
          spanners: spannerIndex[staff.partIndex],
          directionSpans: directionSpans[staff.partIndex],
          multiMeasureRests: multiMeasureRests,
          bowedAboveWhereBegun: bowedAboveWhereBegun,
          // The top staff of the system carries the volta brackets for all of
          // it, the way a conductor's score is written. They are the first
          // part's whichever part that staff belongs to, so that leaving the
          // first part out does not take the endings with it.
          endingsPart: i == 0 ? score.parts.first : null,
          beamsAcrossStaves: [
            if (pass > 0)
              for (final element in beams[staff.partIndex])
                switch (element) {
                  LineElement() => LineElement(
                    from: element.from.translate(0, -below[i]),
                    to: element.to.translate(0, -below[i]),
                    thickness: element.thickness,
                    role: element.role,
                    source: element.source,
                    owner: element.owner,
                  ),
                  BeamElement() => BeamElement(
                    left: element.left.translate(0, -below[i]),
                    right: element.right.translate(0, -below[i]),
                    thickness: element.thickness,
                    role: element.role,
                    source: element.source,
                    owner: element.owner,
                  ),
                  _ => element,
                },
          ],
          otherStaves: [
            if (pass > 0)
              for (var j = 0; j < built.length; j++)
                if (j != i && built[j].partIndex == staff.partIndex)
                  (drawn: built[j].builder, below: below[j] - below[i]),
          ],
        );
      }
      // Only once all of them are built: each was told of the others as they
      // were drawn before.
      for (final MapEntry(key: i, value: builder) in rebuilt.entries) {
        final layout = builder.build(built[i].measures);
        built[i]
          ..builder = builder
          ..layout = layout;
      }

      final asked = [
        0.0,
        for (var i = 1; i < built.length; i++)
          math.max(
            built[i - 1].partIndex == built[i].partIndex
                ? style.staffDistance
                : style.partDistance,
            built[i - 1].layout.contentBottom + built[i].layout.contentTop,
          ),
      ];
      if (pass == 0) {
        gaps = asked;
        joinedParts = {
          for (final staff in built)
            if (staff.builder.isJoinedToAnotherStaff) staff.partIndex,
        };
        if (joinedParts.isEmpty) break;
        continue;
      }
      // Between two staves that are joined, the distance they were built for
      // holds; everywhere else it is what the staves ask.
      bool isBetweenJoinedStaves(int i) =>
          i > 0 &&
          built[i - 1].partIndex == built[i].partIndex &&
          joinedParts.contains(built[i].partIndex);
      final stayed = [
        for (var i = 0; i < built.length; i++)
          if (isBetweenJoinedStaves(i)) gaps[i] else asked[i],
      ];
      final askForMore = [
        for (var i = 0; i < built.length; i++)
          if (isBetweenJoinedStaves(i) && asked[i] > gaps[i] + 0.001) i,
      ];
      if (askForMore.isEmpty || pass == _mostBuildsOfAStaff - 1) {
        gaps = stayed;
        break;
      }
      gaps = [
        for (var i = 0; i < built.length; i++) math.max(stayed[i], asked[i]),
      ];
    }

    // What joins two staves of an instrument is counted by neither: between
    // them it lies in the room they leave. Past the outer staves of the
    // instrument it takes its room from the parts and the systems next to
    // them, as all that is drawn there does.
    if (joinedParts.isNotEmpty) {
      // How far the lines of each staff are below those of the first.
      final below = <double>[];
      var cursor = 0.0;
      for (var i = 0; i < built.length; i++) {
        cursor += gaps[i];
        below.add(cursor);
        cursor += built[i].layout.geometry.height;
      }
      final beams = _beamsAcrossStaves(
        score: score,
        range: range,
        built: built,
        below: below,
      );
      for (final part in joinedParts) {
        final first = built.indexWhere((staff) => staff.partIndex == part);
        final last = built.lastIndexWhere((staff) => staff.partIndex == part);
        final bottomLine = below[last] + built[last].layout.geometry.height;
        var highest = below[first];
        var lowest = bottomLine;
        for (final element in beams[part]) {
          highest = math.min(highest, element.bounds.top);
          lowest = math.max(lowest, element.bounds.bottom);
        }
        for (var i = first; i <= last; i++) {
          for (final element in built[i].builder.drawnToOtherStaves) {
            if (element is! CurveElement) {
              highest = math.min(highest, below[i] + element.bounds.top);
              lowest = math.max(lowest, below[i] + element.bounds.bottom);
              continue;
            }
            // The curve itself and not the box round the points that shape
            // it, which it stays well inside.
            for (var step = 0; step <= 16; step++) {
              final y = below[i] + element.pointAt(step / 16).dy;
              highest = math.min(highest, y - element.thickness / 2);
              lowest = math.max(lowest, y + element.thickness / 2);
            }
          }
        }
        final upper = built[first].layout;
        built[first].layout = StaffLayout(
          geometry: upper.geometry,
          elements: upper.elements,
          contentTop: math.max(upper.contentTop, below[first] - highest),
          contentBottom: upper.contentBottom,
        );
        final lower = built[last].layout;
        built[last].layout = StaffLayout(
          geometry: lower.geometry,
          elements: lower.elements,
          contentTop: lower.contentTop,
          contentBottom: math.max(lower.contentBottom, lowest - bottomLine),
        );
      }
      gaps = [
        for (var i = 0; i < built.length; i++)
          if (i == 0 || built[i - 1].partIndex == built[i].partIndex)
            gaps[i]
          else
            math.max(
              style.partDistance,
              built[i - 1].layout.contentBottom + built[i].layout.contentTop,
            ),
      ];
    }

    // [top] is where the system may begin; the first staff's lines sit below
    // it by however far its contents reach above them, so that a high note
    // with ledger lines does not run into the system above.
    final systemTop =
        top + (built.isEmpty ? 0.0 : built.first.layout.contentTop);

    var cursor = 0.0;
    final staves = <StaffLayout>[];
    final below = <double>[];
    for (var i = 0; i < built.length; i++) {
      final entry = built[i];
      cursor += gaps[i];
      below.add(cursor);
      final placed = StaffLayout(
        geometry: entry.layout.geometry,
        elements: entry.layout.elements,
        contentTop: entry.layout.contentTop,
        contentBottom: entry.layout.contentBottom,
        pageTop: systemTop + cursor,
      );
      staves.add(placed);
      cursor += placed.geometry.height;
    }

    final systemElements = _buildSystemFurniture(
      score: score,
      staves: staves,
      slots: slots,
      multiMeasureRests: multiMeasureRests,
      top: systemTop,
      width: x,
      namedParts: namedParts,
    );
    for (final beams in _beamsAcrossStaves(
      score: score,
      range: range,
      built: built,
      below: below,
    )) {
      systemElements.addAll(beams);
    }

    final contentBottom = built.isEmpty ? 0.0 : built.last.layout.contentBottom;

    return SystemLayout(
      index: systemIndex,
      top: systemTop,
      left: left,
      width: x,
      staves: staves,
      measures: slots,
      elements: systemElements,
      height: cursor + contentBottom,
    );
  }

  /// The parts that are given their staves in the system over [range].
  ///
  /// All of them, unless the style leaves out the empty ones — and even then
  /// all of them where nobody plays: a silence everybody shares is still
  /// music, and a system has to have something in it to be one.
  Set<Part> _partsShownIn(Score score, _SystemRange range) {
    final all = Set<Part>.identity()..addAll(score.parts);
    if (!style.hideEmptyParts) return all;
    final playing = Set<Part>.identity()
      ..addAll(score.parts.where((part) => !_printsOnlyRests(part, range)));
    return playing.isEmpty ? all : playing;
  }

  /// Whether [part] has nothing but rests printed in the measures of [range].
  ///
  /// Asked of what is printed and not only of what sounds: a chord symbol or a
  /// tempo mark over a resting staff is written there for somebody to read.
  /// A direction that prints nothing of its own is not: the end of a hairpin
  /// or of an 8va belongs to what began on an earlier line, and a pedal mark
  /// is not drawn at all.
  bool _printsOnlyRests(Part part, _SystemRange range) {
    for (var i = range.start; i <= range.end; i++) {
      if (i >= part.measures.length) break;
      for (final event in part.measures[i].events) {
        final prints = switch (event) {
          Rest() => false,
          final Chord chord => chord.isPrinted || chord.lyrics.isNotEmpty,
          final Direction direction => direction.types.any(
            (type) => switch (type) {
              DynamicsDirection() ||
              WordsDirection() ||
              MetronomeDirection() ||
              RehearsalDirection() ||
              SegnoDirection() ||
              CodaDirection() => true,
              WedgeDirection(:final type) =>
                type == WedgeType.crescendo || type == WedgeType.diminuendo,
              OctaveShiftDirection(:final type) =>
                type == OctaveShiftType.up || type == OctaveShiftType.down,
              BracketDirection(:final type) => type == BracketType.start,
              PedalDirection() || UnknownDirection() => false,
            },
          ),
          _ => true,
        };
        if (prints) return false;
      }
    }
    return true;
  }

  /// The beams that join notes on two staves of an instrument, and the stems
  /// that end at them, for each part of [score], in the y of the system.
  ///
  /// [below] is how far the lines of each staff of [built] are below those of
  /// the first. How long a stem from the left hand to a beam shared with the
  /// right has to be depends on where both staves were put, so these are
  /// worked out here and not by either staff. Left to the staves, each note
  /// of such a group was printed on its own with a flag.
  List<List<LayoutElement>> _beamsAcrossStaves({
    required Score score,
    required _SystemRange range,
    required List<_BuiltStaff> built,
    required List<double> below,
  }) {
    final byPart = [for (final _ in score.parts) <LayoutElement>[]];
    // Each stem left undrawn, with its notes in the system's own y.
    final stems = Map<Chord, UndrawnStem>.identity();
    final tops = Map<Chord, double>.identity();
    final bottoms = Map<Chord, double>.identity();
    for (var i = 0; i < built.length; i++) {
      for (final stem in built[i].builder.undrawnStems) {
        stems[stem.chord] = stem;
        tops[stem.chord] = stem.top + below[i];
        bottoms[stem.chord] = stem.bottom + below[i];
      }
    }
    if (stems.isEmpty) return byPart;

    for (var p = 0; p < score.parts.length; p++) {
      final part = score.parts[p];
      final elements = byPart[p];
      for (var m = range.start; m <= range.end; m++) {
        if (m >= part.measures.length) break;
        for (final group in beamGroupsAcrossStaves(part.measures[m])) {
          final chords = [
            for (final chord in group)
              if (stems.containsKey(chord)) chord,
          ];
          if (chords.length < 2) continue;
          final first = chords.first;
          final last = chords.last;

          // A stem the score leaves to the layout was turned by its staff
          // for the notes of that staff alone. Under a beam to another staff
          // it goes towards the other hand: down from the upper staff of the
          // group and up from the others, with the beam between them.
          final upperStaff = chords
              .map((chord) => chord.staff)
              .reduce(math.min);
          bool isMeantUp(Chord chord) => switch (chord.stem) {
            StemDirection.up => true,
            StemDirection.down => false,
            StemDirection.none ||
            StemDirection.double => chord.staff != upperStaff,
          };

          final scale = stems[first]!.scale;
          final thickness = style.lines.beamThickness * scale;
          final gap = style.lines.beamSpacing * scale;
          final levels = chords
              .map((chord) => chord.rhythm.type.flagCount)
              .reduce(math.max);
          // From the outside of the outermost beam to the inside of the one
          // nearest the notes.
          double depthOf(int beams) =>
              (beams - 1) * (thickness + gap) + thickness;
          final depth = depthOf(levels);
          final forInnerBeams = math.max(0, levels - 2) * (thickness + gap);

          // Between the two hands where there is room for it: under the
          // notes whose stems go down and over the ones whose stems go up,
          // halfway from the one to the other. Otherwise on the side the
          // first stem points to, past every note of the group.
          final lowestOfStemsDown = [
            for (final chord in chords)
              if (!isMeantUp(chord)) bottoms[chord]!,
          ].fold(double.negativeInfinity, math.max);
          final highestOfStemsUp = [
            for (final chord in chords)
              if (isMeantUp(chord)) tops[chord]!,
          ].fold(double.infinity, math.min);
          final between =
              lowestOfStemsDown.isFinite &&
              highestOfStemsUp.isFinite &&
              highestOfStemsUp - lowestOfStemsDown > depth + 1;
          final above = !between && isMeantUp(first);

          // Where the beam is on one side of all the notes, every stem goes
          // to that side, whichever way it was meant to: and a stem stands
          // on the side of its notes that it is drawn from.
          bool goesUp(Chord chord) => between ? isMeantUp(chord) : above;
          double stemX(Chord chord) => goesUp(chord) == stems[chord]!.up
              ? stems[chord]!.x
              : stems[chord]!.xTurnedRound;
          final firstX = stemX(first);

          // The top of the stack of beams at the first stem, and how it
          // climbs or falls from there.
          var slope = 0.0;
          double stackTop;
          if (between) {
            stackTop = (lowestOfStemsDown + highestOfStemsUp) / 2 - depth / 2;
          } else {
            // As a beam on one staff: it follows the notes, gently, and is
            // moved out until no stem is shorter than a stem may be.
            final span = stemX(last) - firstX;
            final outerOf = above ? tops : bottoms;
            slope = span == 0
                ? 0.0
                : ((outerOf[last]! - outerOf[first]!) / span).clamp(
                    -0.25,
                    0.25,
                  );
            final length = style.stemLength * scale + forInnerBeams;
            var outer = above
                ? tops[first]! - length
                : bottoms[first]! + length;
            for (final chord in chords) {
              final stem = stems[chord]!;
              final at = outer + slope * (stemX(chord) - firstX);
              final shortfall =
                  style.minimumStemLength * stem.scale +
                  forInnerBeams -
                  (above ? tops[chord]! - at : at - bottoms[chord]!);
              if (shortfall > 0) outer += above ? -shortfall : shortfall;
            }
            stackTop = above ? outer : outer - depth;
          }
          double stackTopAt(double x) => stackTop + slope * (x - firstX);

          // The beams are counted from the far end of the stems that go up,
          // when there are any, and from that of the stems that go down when
          // the whole group hangs from its beam.
          final countedFromTop = between || above;
          double beamCentreAt(double x, int level) {
            final inwards = (level - 1) * (thickness + gap) + thickness / 2;
            return countedFromTop
                ? stackTopAt(x) + inwards
                : stackTopAt(x) + depth - inwards;
          }

          for (final chord in chords) {
            final stem = stems[chord]!;
            final own = depthOf(chord.rhythm.type.flagCount);
            // A stem goes through the beams of its own note to the far side
            // of the last of them.
            final x = stemX(chord);
            final end = goesUp(chord)
                ? (countedFromTop ? stackTopAt(x) : stackTopAt(x) + depth - own)
                : (countedFromTop
                      ? stackTopAt(x) + own
                      : stackTopAt(x) + depth);
            elements.add(
              LineElement(
                from: Offset(x, goesUp(chord) ? bottoms[chord]! : tops[chord]!),
                to: Offset(x, end),
                thickness: style.lines.stemThickness * stem.scale,
                role: ElementRole.stem,
                source: chord,
                owner: chord,
              ),
            );
          }

          for (var level = 1; level <= levels; level++) {
            var from = -1;
            for (var i = 0; i < chords.length; i++) {
              final hasLevel = chords[i].beams.any(
                (beam) => beam.level == level,
              );
              if (hasLevel && from < 0) from = i;
              final ends = !hasLevel || i == chords.length - 1;
              if (!ends || from < 0) continue;
              final to = hasLevel ? i : i - 1;

              var leftX = stemX(chords[from]);
              var rightX = stemX(chords[to]);
              if (to == from) {
                // A lone short note inside the group has a hook: back
                // towards the note before when the file says so, and at the
                // end of the group whatever it says, where there is nothing
                // after it to reach towards.
                final state = chords[from].beams
                    .firstWhere((beam) => beam.level == level)
                    .state;
                final backward =
                    state == BeamState.backwardHook ||
                    (state != BeamState.forwardHook &&
                        from == chords.length - 1);
                if (backward) {
                  leftX -= 1;
                } else {
                  rightX += 1;
                }
              }
              elements.add(
                BeamElement(
                  left: Offset(leftX, beamCentreAt(leftX, level)),
                  right: Offset(rightX, beamCentreAt(rightX, level)),
                  thickness: thickness,
                  role: ElementRole.beam,
                  source: chords[from],
                  owner: chords[from],
                ),
              );
              from = -1;
            }
          }
        }
      }
    }
    return byPart;
  }

  /// Barlines that run between staves, part brackets and part names.
  List<LayoutElement> _buildSystemFurniture({
    required Score score,
    required List<StaffLayout> staves,
    required List<MeasureSlot> slots,
    required MultiMeasureRests multiMeasureRests,
    required double top,
    required double width,
    required Set<Part> namedParts,
  }) {
    final elements = <LayoutElement>[];
    if (staves.isEmpty) return elements;

    double localY(StaffLayout staff, double offset) =>
        staff.pageTop - top + offset;

    // Group the staves belonging to one part, so a piano's two staves are
    // joined by a brace and share their barlines.
    var index = 0;
    while (index < staves.length) {
      final part = staves[index].part;
      var last = index;
      while (last + 1 < staves.length &&
          identical(staves[last + 1].part, part)) {
        last++;
      }
      if (last > index) {
        final topY = localY(staves[index], 0);
        final bottomY = localY(staves[last], staves[last].geometry.height);
        elements
          ..add(
            LineElement(
              from: Offset(0, topY),
              to: Offset(0, bottomY),
              thickness: style.lines.thinBarlineThickness,
              role: ElementRole.bracket,
              source: part,
            ),
          )
          // What says at a glance that two staves are one instrument. The line
          // above only joins them; the brace is what makes them a keyboard.
          ..add(_brace(topY, bottomY, at: _braceEdge, source: part));
        // The barline between the staves of one part is the one drawn on each
        // staff, carried across the gap, so that a closing repeat runs through
        // the brace unbroken. It is taken from what the staff drew and not
        // decided again here: which barlines a measure prints depends on its
        // neighbours and on where the system breaks, and decided twice the
        // two disagreed, with a stray stroke across the gap beside a barline
        // the staves had left out.
        for (final element in staves[index].elements) {
          if (element is! LineElement || element.role != ElementRole.barline) {
            continue;
          }
          elements.add(
            LineElement(
              from: Offset(element.from.dx, topY),
              to: Offset(element.from.dx, bottomY),
              thickness: element.thickness,
              dashLength: element.dashLength,
              gapLength: element.gapLength,
              role: ElementRole.barline,
              source: part,
            ),
          );
        }
      }
      index = last + 1;
    }

    for (final group in score.partGroups) {
      final members = [
        for (final staff in staves)
          if (score.parts.indexOf(staff.part) >= group.startPartIndex &&
              score.parts.indexOf(staff.part) <= group.endPartIndex)
            staff,
      ];
      if (members.isEmpty) continue;
      final topY = localY(members.first, 0);
      final bottomY = localY(members.last, members.last.geometry.height);
      if (group.symbol == GroupSymbol.none) continue;
      if (group.symbol == GroupSymbol.brace) {
        elements.add(_brace(topY, bottomY, at: _braceEdge, source: group));
        continue;
      }
      // Outside the braces inside *this* group, not every brace in the
      // system: a bracket around the woodwinds has none within it and belongs
      // hard against the system's line, whatever the keyboards further down
      // are doing.
      final x = -_bracketLane(members);
      elements
        ..add(
          LineElement(
            from: Offset(x, topY),
            to: Offset(x, bottomY),
            thickness: style.lines.bracketThickness,
            role: ElementRole.bracket,
            source: group,
          ),
        )
        // A bracket is a stroke with a hook curling out at each end. Drawn as
        // a bare line it reads as a barline that has escaped the staff, which
        // is what it looked like.
        ..add(
          GlyphElement(
            glyph: NotationGlyphs.bracketTop,
            origin: Offset(x - style.lines.bracketThickness / 2, topY),
            role: ElementRole.bracket,
            size: metrics.glyphSize(NotationGlyphs.bracketTop),
            aboveOrigin: metrics.glyphTop(NotationGlyphs.bracketTop),
            source: group,
          ),
        )
        ..add(
          GlyphElement(
            glyph: NotationGlyphs.bracketBottom,
            origin: Offset(x - style.lines.bracketThickness / 2, bottomY),
            role: ElementRole.bracket,
            size: metrics.glyphSize(NotationGlyphs.bracketBottom),
            aboveOrigin: metrics.glyphTop(NotationGlyphs.bracketBottom),
            source: group,
          ),
        );
    }

    // The line down the left of every system, joining everything in it. It is
    // what tells the eye where one line of music begins and how far down it
    // reaches — without it a system of many parts reads as loose staves.
    if (staves.length > 1) {
      elements.add(
        LineElement(
          from: Offset(0, localY(staves.first, 0)),
          to: Offset(0, localY(staves.last, staves.last.geometry.height)),
          thickness: style.lines.thinBarlineThickness,
          role: ElementRole.barline,
          source: staves.first.part,
        ),
      );
    }

    // Measure numbers ride above the top staff of the system, over the barline
    // that opens the measure rather than over its first note, which is where a
    // reader looks for them.
    final numbering = style.measureNumbers;
    if (numbering != MeasureNumbering.none) {
      final fontSize = style.partNameFontSize * 0.8;
      final topStaff = staves.first;
      for (var i = 0; i < slots.length; i++) {
        final slot = slots[i];
        if (!numbering.showsAt(index: slot.index, startsSystem: i == 0)) {
          continue;
        }
        // A measure that is not printed has no barline to hang a number on.
        if (multiMeasureRests.hides(slot.index)) continue;
        final label = _measureLabel(score, slot.index);
        if (label.isEmpty) continue;
        final size = metrics.measureText(label, fontSize: fontSize);
        // Just above the staff at the barline, not above the tallest thing in
        // the system: a number floating over the top of a run of high notes
        // has come loose from the bar it counts. It still steps over whatever
        // is directly beneath it.
        // The bracket's hook curls rightwards over the corner of the staff,
        // which is where the first number of a system would otherwise be
        // written.
        // Centred on the line, except at the head of a system where there is
        // no measure before it to borrow room from and the bracket's hook
        // curls over the corner.
        var left = i == 0 ? slot.left : slot.left - size.width / 2;
        if (i == 0) {
          for (final element in elements) {
            if (element.role != ElementRole.bracket) continue;
            if (element.bounds.right <= slot.left) continue;
            left = math.max(left, element.bounds.right + 0.3);
          }
        }

        // One height for the whole score, just above the staff, and standing
        // on the measure line rather than beside it. A barline has air on both
        // sides of it by construction — the measure before ends a barlineGap
        // short of it, the measure after starts a padding past it — so a
        // number centred there is in white space and needs nothing moved for
        // it. Lifting it instead put the number of one bar higher than the
        // next for no reason a reader can see.
        //
        // The head of a system is the exception: there is no measure before to
        // borrow room from, and a clef stands where the number would. It goes
        // above the clef there, which is one fixed height too, because every
        // system starts with the same clef.
        var above = -0.7;
        for (final element in topStaff.elements) {
          // A volta bracket runs over the staff at exactly the height a number
          // is written at, so the number goes above the bracket instead. At
          // the head of a system there is a clef in the way as well.
          final inTheWay =
              element.role == ElementRole.ending ||
              (i == 0 &&
                  (element.role == ElementRole.clef ||
                      element.role == ElementRole.keySignature ||
                      element.role == ElementRole.timeSignature));
          if (!inTheWay) continue;
          final box = element.bounds;
          if (box.right < left - 0.2 || box.left > left + size.width + 0.2) {
            continue;
          }
          above = math.min(above, box.top - 0.4);
        }
        final top = localY(topStaff, above);
        elements.add(
          TextElement(
            text: label,
            origin: Offset(left, top),
            fontSize: fontSize,
            role: ElementRole.measureNumber,
            measuredWidth: size.width,
          ),
        );
      }
    }

    // Names go outside the braces and brackets, since they are right-aligned
    // to this edge and would otherwise be written across them.
    final hasBracket = score.partGroups.any(
      (group) =>
          group.symbol != GroupSymbol.none && group.symbol != GroupSymbol.brace,
    );
    final nameLane = math.max(
      hasBracket
          ? _bracketLane(staves) + style.lines.bracketThickness / 2 + 0.4
          : -_braceEdge + _widestBrace(staves) + 0.4,
      1.5,
    );

    // The first system a part is in names it in full; later systems use the
    // short name, which is what the abbreviation is for. That is the first
    // system of the score, unless the part was left out of it.
    for (var i = 0; i < staves.length; i++) {
      final staff = staves[i];
      if (staff.staffNumber != 1) continue;
      final isNamedInFull = !namedParts.contains(staff.part);
      final name = isNamedInFull
          ? (staff.part.printName ? staff.part.name : '')
          : (staff.part.printAbbreviation ? staff.part.abbreviation ?? '' : '');
      if (name.isEmpty) continue;
      final fontSize = isNamedInFull
          ? style.partNameFontSize
          : style.partNameFontSize * 0.9;
      // "Clarinet in B♭" is what the instrument is called, and the flat is not
      // a letter: it is taken from the music font and the name is laid out as
      // a row of pieces.
      final pieces = metrics.splitSigns(
        name,
        fontSize: fontSize,
        role: ElementRole.partName,
      );
      var nameWidth = 0.0;
      for (final piece in pieces) {
        nameWidth += piece.width;
      }
      // A name belongs to the instrument, not to the first of its staves, so
      // for a part on more than one it is centred on the brace rather than
      // left hanging beside the right hand of a piano.
      var lastOfPart = i;
      while (lastOfPart + 1 < staves.length &&
          identical(staves[lastOfPart + 1].part, staff.part)) {
        lastOfPart++;
      }
      final centre =
          (localY(staff, 0) +
              localY(staves[lastOfPart], staves[lastOfPart].geometry.height)) /
          2;
      final baseline = centre + style.partNameFontSize * 0.3;
      var penX = -nameLane - nameWidth;
      for (final piece in pieces) {
        final glyph = piece.glyph;
        elements.add(
          glyph == null
              ? TextElement(
                  text: piece.text!,
                  origin: Offset(penX, baseline),
                  fontSize: fontSize,
                  role: ElementRole.partName,
                  measuredWidth: piece.width,
                  source: staff.part,
                )
              : GlyphElement(
                  glyph: glyph,
                  origin: Offset(penX, baseline - fontSize * 0.28),
                  role: ElementRole.partName,
                  scale: piece.scale,
                  size: metrics.glyphSize(glyph) * piece.scale,
                  aboveOrigin: metrics.glyphTop(glyph) * piece.scale,
                  source: staff.part,
                ),
        );
        penX += piece.width;
      }
    }

    return elements;
  }

  // ---------------------------------------------------------------- header

  List<LayoutElement> _buildHeader(Score score, double width) {
    final elements = <LayoutElement>[];
    var y = style.pageMargin + style.titleFontSize;

    final title = score.metadata.title;
    if (title != null && title.isNotEmpty) {
      final size = metrics.measureText(
        title,
        fontSize: style.titleFontSize,
        bold: true,
      );
      elements.add(
        TextElement(
          text: title,
          origin: Offset(width / 2, y),
          fontSize: style.titleFontSize,
          alignment: TextAlignment.center,
          bold: true,
          role: ElementRole.text,
          measuredWidth: size.width,
          source: score.metadata,
        ),
      );
      y += style.titleFontSize * 1.1;
    }

    final composer = score.metadata.composer;
    if (composer != null && composer.isNotEmpty) {
      final size = metrics.measureText(
        composer,
        fontSize: style.subtitleFontSize,
        italic: true,
      );
      elements.add(
        TextElement(
          text: composer,
          origin: Offset(width - style.pageMargin, y),
          fontSize: style.subtitleFontSize,
          alignment: TextAlignment.right,
          italic: true,
          role: ElementRole.text,
          measuredWidth: size.width,
          source: score.metadata,
        ),
      );
      y += style.subtitleFontSize * 1.2;
    }

    return elements;
  }

  double _extentOf(List<LayoutElement> elements) {
    var bottom = 0.0;
    for (final element in elements) {
      bottom = math.max(bottom, element.bounds.bottom);
    }
    return bottom == 0 ? 0 : bottom - style.pageMargin + style.systemDistance;
  }

  /// The indent needed for the widest part name or abbreviation printed at the
  /// left of a system.
  double _partNameWidth(Score score) {
    var widest = 0.0;
    for (final part in score.parts) {
      double widthOf(String text, double fontSize) {
        var total = 0.0;
        for (final piece in metrics.splitSigns(
          text,
          fontSize: fontSize,
          role: ElementRole.partName,
        )) {
          total += piece.width;
        }
        return total;
      }

      if (part.printName && part.name.isNotEmpty) {
        widest = math.max(widest, widthOf(part.name, style.partNameFontSize));
      }
      final abbreviation = part.abbreviation;
      if (part.printAbbreviation &&
          abbreviation != null &&
          abbreviation.isNotEmpty) {
        widest = math.max(
          widest,
          widthOf(abbreviation, style.partNameFontSize * 0.9),
        );
      }
    }
    // Even a score with no names printed has a brace or a bracket hanging off
    // the left of every system, and clipping those at the page margin is what
    // it looks like when the indent only counts the words.
    var furniture = 0.0;
    for (final part in score.parts) {
      if (part.staffCount > 1) {
        furniture = math.max(furniture, _braceWidth(_staffSpan(part)));
      }
    }
    var lane = -_braceEdge + furniture;
    if (score.partGroups.any((group) => group.symbol != GroupSymbol.none)) {
      lane = -_bracketRightEdge(furniture) + style.lines.bracketThickness;
    }
    return (widest == 0 ? 0 : widest + 1) + math.max(lane + 0.4, 1.5);
  }

  /// What a measure is called, which is what the source said rather than a
  /// count of our own: a pickup is measure 0 or unnumbered, and inserted
  /// measures are 12a and 12b.
  String _measureLabel(Score score, int index) {
    for (final part in score.parts) {
      if (index >= part.measures.length) continue;
      final measure = part.measures[index];
      if (measure.implicit) return '';
      return measure.number;
    }
    return '';
  }

  /// A rough vertical span for one part's staves, for measuring its brace
  /// before any system has been laid out.
  double _staffSpan(Part part) =>
      (part.staffCount - 1) * style.staffDistance +
      part.staffCount * (style.staffLineCount - 1);
}

/// How full the last system has to be before it is stretched to the margin.
const double _lastSystemFillThreshold = 0.6;

class _SystemRange {
  _SystemRange({
    required this.start,
    required this.end,
    required this.furniture,
  });

  final int start;
  final int end;

  /// Width of the clef, key and time signature printed at the system's start.
  final double furniture;
}

/// A score with everything worked out that is the same on a page of any
/// width: what each of its measures holds, and how much room each needs.
///
/// Made by [LayoutEngine.measure] and laid out, to as many widths as wanted,
/// by [LayoutEngine.layoutMeasured].
class MeasuredScore {
  MeasuredScore._({
    required this.score,
    required LayoutEngine measuredBy,
    required List<int> measuresOfEachPart,
    required List<List<MusicalContext>> contextsByPart,
    required List<SpannerIndex> spannerIndex,
    required List<DirectionSpans> directionSpans,
    required MultiMeasureRests multiMeasureRests,
    required List<MeasureSpacing> plans,
  }) : _measuredBy = measuredBy,
       _measuresOfEachPart = measuresOfEachPart,
       _contextsByPart = contextsByPart,
       _spannerIndex = spannerIndex,
       _directionSpans = directionSpans,
       _multiMeasureRests = multiMeasureRests,
       _plans = plans;

  /// The score that was measured.
  final Score score;

  final LayoutEngine _measuredBy;

  /// How many measures each part of [score] had when it was measured.
  final List<int> _measuresOfEachPart;

  /// Whether [score] still has the parts it was measured with, each as many
  /// measures long.
  ///
  /// One that has gained or lost a part or a measure since has no room
  /// measured for it, and cannot be laid out from this. It does not tell
  /// whether the notes are still the same: a score is to be measured again
  /// after any change to it.
  bool get scoreHasKeptItsMeasures {
    if (score.parts.length != _measuresOfEachPart.length) return false;
    for (final (index, part) in score.parts.indexed) {
      if (part.measures.length != _measuresOfEachPart[index]) return false;
    }
    return true;
  }

  /// The clefs, keys and time in force at the start of each measure, for
  /// each part.
  final List<List<MusicalContext>> _contextsByPart;
  final List<SpannerIndex> _spannerIndex;
  final List<DirectionSpans> _directionSpans;
  final MultiMeasureRests _multiMeasureRests;

  /// The room each measure of the score needs, across all of its parts.
  final List<MeasureSpacing> _plans;
}

/// One staff of a system: what it is built from, and what was built.
class _BuiltStaff {
  _BuiltStaff({
    required this.partIndex,
    required this.staffNumber,
    required this.measures,
    required this.lineCount,
  });

  final int partIndex;
  final int staffNumber;
  final List<StaffMeasure> measures;
  final int lineCount;

  /// The builder that drew the staff last, which knows where its notes are.
  late StaffContentBuilder builder;
  late StaffLayout layout;
}

/// How often a staff is built at most: once on its own, and then, if a beam
/// or a slur joins it to another staff of its instrument, until the two stay
/// where they were put.
const int _mostBuildsOfAStaff = 4;
