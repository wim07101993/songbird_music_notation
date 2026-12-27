import 'dart:math' as math;
import 'dart:ui';

import 'package:songbird_music_notation/src/layout/engraving_style.dart';
import 'package:songbird_music_notation/src/layout/layout_engine.dart';
import 'package:songbird_music_notation/src/layout/paper_size.dart';
import 'package:songbird_music_notation/src/layout/score_layout.dart';
import 'package:songbird_score/songbird_score.dart';

/// A score engraved for paper: its systems shared out over sheets.
class ScorePages {
  ScorePages._(
    this.pages,
    this.staffSpace,
  );

  /// Engraves [score] with [engine] to the width of [paper], its staves
  /// [staffHeight] millimetres high.
  ///
  /// They are made smaller where a system is higher than a sheet, as that of
  /// a whole orchestra is: a system cannot be broken over two pages.
  factory ScorePages.layOut({
    required Score score,
    required LayoutEngine engine,
    required PaperSize paper,
    required double staffHeight,
  }) {
    if (!(staffHeight > 0 && staffHeight.isFinite)) {
      throw ArgumentError.value(staffHeight, 'staffHeight', 'is no height');
    }
    final margin = engine.style.pageMargin;
    final measured = engine.measure(score);
    var staffSpace = staffHeight / 4;
    var layout = engine.layoutMeasured(
      measured,
      width: paper.width / staffSpace,
    );
    // Smaller staves break into other systems, which may have more above and
    // below them than the ones that were measured. It settles at once or
    // nearly so.
    for (var attempt = 0; attempt < 8; attempt++) {
      final needed = _neededHeight(layout, margin);
      if (needed * staffSpace <= paper.height) break;
      staffSpace = paper.height / needed * 0.995;
      layout = engine.layoutMeasured(
        measured,
        width: paper.width / staffSpace,
      );
    }
    return ScorePages._(
      _pagesOf(
        layout,
        engine.style,
        Size(paper.width / staffSpace, paper.height / staffSpace),
      ),
      staffSpace,
    );
  }

  /// Each sheet as a layout of its own, all of one size. The first has the
  /// title.
  final List<ScoreLayout> pages;

  /// How far apart the lines of a staff are, in millimetres.
  final double staffSpace;

  static double _inkTop(SystemLayout system) =>
      system.top - (system.staves.isEmpty ? 0 : system.staves.first.contentTop);

  static double _inkBottom(SystemLayout system) => system.top + system.height;

  /// How high a sheet has to be for every system to fit on one, and for the
  /// first to fit under the title.
  static double _neededHeight(ScoreLayout layout, double margin) {
    var needed = 0.0;
    for (final (index, system) in layout.systems.indexed) {
      final from = index == 0 ? 0.0 : _inkTop(system) - margin;
      needed = math.max(needed, _inkBottom(system) + margin - from);
    }
    return needed;
  }

  static List<ScoreLayout> _pagesOf(
    ScoreLayout layout,
    EngravingStyle style,
    Size size,
  ) {
    final bottom = size.height - style.pageMargin;
    final sheets = <List<SystemLayout>>[[]];
    // How far up the systems of the sheet being filled are moved from where
    // they are in the layout, which is one long page.
    var up = 0.0;
    for (final system in layout.systems) {
      final isFirst = identical(system, layout.systems.first);
      final isFull = _inkBottom(system) - up > bottom + 0.001;
      if (!isFirst && (isFull || _asksForNewPage(system, layout, style))) {
        sheets.add([]);
        up = _inkTop(system) - style.pageMargin;
      }
      sheets.last.add(_movedUp(system, up));
    }
    return [
      for (final (index, systems) in sheets.indexed)
        ScoreLayout(
          score: layout.score,
          systems: systems,
          headerElements: index == 0 ? layout.headerElements : const [],
          size: size,
          staffSpace: layout.staffSpace,
        ),
    ];
  }

  static bool _asksForNewPage(
    SystemLayout system,
    ScoreLayout layout,
    EngravingStyle style,
  ) {
    if (!style.honourSystemBreaks || system.measures.isEmpty) return false;
    final index = system.measures.first.index;
    return layout.score.parts.any(
      (part) =>
          index < part.measures.length &&
          (part.measures[index].printHint?.newPage ?? false),
    );
  }

  static SystemLayout _movedUp(SystemLayout system, double by) => SystemLayout(
    index: system.index,
    top: system.top - by,
    left: system.left,
    width: system.width,
    staves: [
      for (final staff in system.staves)
        StaffLayout(
          geometry: staff.geometry,
          elements: staff.elements,
          contentTop: staff.contentTop,
          contentBottom: staff.contentBottom,
          pageTop: staff.pageTop - by,
        ),
    ],
    measures: system.measures,
    elements: system.elements,
    height: system.height,
  );
}
