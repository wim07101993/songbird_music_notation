import 'dart:math' as math;

import 'package:songbird_music_notation/src/layout/layout_elements.dart';

/// What has been drawn on a staff so far, in the order it was drawn.
///
/// A staff is engraved in passes, and much of what a pass writes is put where
/// the passes before it left room: a dynamic under the lowest note above it,
/// a slur over the accidentals between its ends. Those are questions about
/// everything drawn up to that moment, and they are asked here, of the one
/// list that everything is added to.
class DrawnElements extends Iterable<LayoutElement> {
  DrawnElements({required this.staffHeight});

  /// The distance from the top line of the staff to its bottom line.
  final double staffHeight;

  final List<LayoutElement> _elements = [];

  @override
  Iterator<LayoutElement> get iterator => _elements.iterator;

  @override
  int get length => _elements.length;

  @override
  LayoutElement get last => _elements.last;

  void add(LayoutElement element) => _elements.add(element);

  void removeWhere(bool Function(LayoutElement element) test) =>
      _elements.removeWhere(test);

  /// Takes back everything drawn after the first [count] elements.
  ///
  /// Measuring something and drawing it are the same walk, so what only has
  /// to be measured is drawn and then taken back.
  void takeBackAfter(int count) =>
      _elements.removeRange(count, _elements.length);

  /// How far what is drawn between [left] and [right] reaches, on the side
  /// [above] names: the y of its highest ink, or of its lowest.
  ///
  /// The staff lines and the ledger lines are not counted, and nor are the
  /// tuplets unless [ignoreTuplets] is false. Where nothing is drawn it is
  /// the top line of the staff, or the bottom one.
  double reach(
    double left,
    double right, {
    required bool above,
    bool ignoreTuplets = true,
  }) {
    var reach = above ? double.infinity : double.negativeInfinity;
    for (final element in _elements) {
      if (element.role == ElementRole.staffLine ||
          element.role == ElementRole.ledgerLine ||
          (ignoreTuplets && element.role == ElementRole.tuplet)) {
        continue;
      }
      final box = element.bounds;
      if (box.right < left - 0.1 || box.left > right + 0.1) continue;
      reach = above ? math.min(reach, box.top) : math.max(reach, box.bottom);
    }
    return reach.isFinite ? reach : (above ? 0 : staffHeight);
  }

  /// The y of the highest and of the lowest ink drawn, the staff lines and
  /// [leftOut] not counted: the top and the bottom line of the staff where
  /// nothing is.
  ({double top, double bottom}) extentWithout(Set<LayoutElement> leftOut) {
    var top = double.infinity;
    var bottom = double.negativeInfinity;
    for (final element in _elements) {
      if (element.role == ElementRole.staffLine) continue;
      if (leftOut.contains(element)) continue;
      final bounds = element.bounds;
      if (bounds.top < top) top = bounds.top;
      if (bounds.bottom > bottom) bottom = bounds.bottom;
    }
    if (top.isInfinite) top = 0;
    if (bottom.isInfinite) bottom = staffHeight;
    return (top: top, bottom: bottom);
  }
}
