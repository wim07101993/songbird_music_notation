import 'package:songbird_score/src/model/direction.dart';
import 'package:songbird_score/src/model/event.dart';
import 'package:songbird_score/src/model/part.dart';
import 'package:songbird_score/src/theory/fraction.dart';

/// A stretch of a part that one direction opens and a later one closes: the
/// reach of an 8va line, of the bracket written after a barré, or of a
/// hairpin.
class DirectionSpan {
  const DirectionSpan({
    required this.start,
    required this.opening,
    required this.startMeasure,
    this.stop,
    this.closing,
    this.endMeasure,
    this.endPosition,
  });

  /// The direction that opens it.
  final Direction start;

  /// Which of the things [start] says is the one that opens it: an
  /// [OctaveShiftDirection], a [BracketDirection] or a [WedgeDirection].
  final DirectionType opening;

  /// Index of the measure [start] is written in.
  final int startMeasure;

  /// The direction that closes it, or null when nothing ever does.
  final Direction? stop;

  /// Which of the things [stop] says is the one that closes it.
  final DirectionType? closing;

  /// Index of the last measure it reaches into, or null for a span that is
  /// never closed and so runs to the end of the part.
  final int? endMeasure;

  /// The moment of [endMeasure] it ends before, or null when it takes the
  /// whole of that measure.
  final Fraction? endPosition;

  /// The staff of the part it runs along.
  int get staff => start.staff;

  /// How many octaves lower than they sound the notes under it are written:
  /// one for an 8va, minus one for an 8vb, nothing for a bracket or a
  /// hairpin.
  int get octavesWrittenBelowSounding => switch (opening) {
    OctaveShiftDirection(:final type, :final diatonicOffset) =>
      (type == OctaveShiftType.down ? 1 : -1) * (diatonicOffset ~/ 7),
    _ => 0,
  };

  /// Whether the moment [position] of measure [measure] lies under it.
  bool covers(int measure, Fraction position) {
    if (measure < startMeasure) return false;
    if (measure == startMeasure && position < start.position) return false;
    final last = endMeasure;
    if (last == null) return true;
    if (measure != last) return measure < last;
    final before = endPosition;
    return before == null || position < before;
  }
}

/// The 8va lines, brackets and hairpins of one part, each start paired with
/// its stop.
///
/// MusicXML writes the two ends of such a line as two separate directions,
/// often measures apart and on different systems. Paired once for the whole
/// part, a staff can ask which lines pass through the measures it is drawing,
/// and a note can ask whether one of them moves it — without either reading
/// the part from its beginning to find out.
///
/// The two ends are paired by what the file says of them and not by where
/// they are printed. The end of a hairpin need not say which side of the
/// staff it is on, and is on the side its start is.
class DirectionSpans {
  DirectionSpans(
    Part part,
  ) {
    // By kind and number, which is how the file tells two lines running at
    // once apart — and by staff as well, because it only has to tell apart
    // the lines that run at once where they are written. A piano part is
    // written one staff after the other, so the line over its upper staff is
    // closed before the one under its lower staff is begun, and both are
    // number 1. Paired here in the order they sound, those two run together.
    final open =
        <
          (Type, int, int),
          ({Direction start, DirectionType opening, int measure})
        >{};

    void close(
      (Type, int, int) key,
      int measure,
      Fraction position, [
      Direction? stop,
      DirectionType? closing,
    ]) {
      final begun = open.remove(key);
      if (begun == null) return;
      // A stop written at the head of a measure closes a line that ran to the
      // end of the measure before: nothing of the new measure is under it,
      // and the hook belongs before the barline, not after it.
      final endsWithMeasureBefore =
          position <= Fraction.zero && measure > begun.measure;
      final span = DirectionSpan(
        start: begun.start,
        opening: begun.opening,
        startMeasure: begun.measure,
        stop: stop,
        closing: closing,
        endMeasure: endsWithMeasureBefore ? measure - 1 : measure,
        endPosition: endsWithMeasureBefore ? null : position,
      );
      all.add(span);
      (_openedBy[begun.start] ??= []).add(span);
    }

    for (var m = 0; m < part.measures.length; m++) {
      final events = part.measures[m].events;
      // In the order they happen, and for two at one moment the order the
      // file wrote them in: a line may stop and the next begin on one beat.
      final directions =
          [
            for (var i = 0; i < events.length; i++)
              if (events[i] case final Direction direction) (i, direction),
          ]..sort((a, b) {
            final byMoment = a.$2.position.compareTo(b.$2.position);
            return byMoment != 0 ? byMoment : a.$1.compareTo(b.$1);
          });

      for (final (_, direction) in directions) {
        for (final type in direction.types) {
          final (
            bool opens,
            bool closes,
            (Type, int, int) key,
          ) = switch (type) {
            OctaveShiftDirection(:final type, :final number) => (
              type == OctaveShiftType.up || type == OctaveShiftType.down,
              type == OctaveShiftType.stop,
              (OctaveShiftDirection, number, direction.staff),
            ),
            BracketDirection(:final type, :final number) => (
              type == BracketType.start,
              type == BracketType.stop,
              (BracketDirection, number, direction.staff),
            ),
            WedgeDirection(:final type, :final number) => (
              type == WedgeType.crescendo || type == WedgeType.diminuendo,
              type == WedgeType.stop,
              (WedgeDirection, number, direction.staff),
            ),
            _ => (false, false, (Null, 0, 0)),
          };
          if (closes) {
            close(key, m, direction.position, direction, type);
            _closers.add(direction);
          }
          if (opens) {
            // A line begun while the one before it is still running ends that
            // one where it begins.
            close(key, m, direction.position);
            open[key] = (start: direction, opening: type, measure: m);
          }
        }
      }
    }
    for (final begun in open.values) {
      final span = DirectionSpan(
        start: begun.start,
        opening: begun.opening,
        startMeasure: begun.measure,
      );
      all.add(span);
      (_openedBy[begun.start] ??= []).add(span);
    }

    for (final span in all) {
      final octaves = span.octavesWrittenBelowSounding;
      if (octaves == 0) continue;
      final last = span.endMeasure ?? part.measures.length - 1;
      for (var m = span.startMeasure; m <= last; m++) {
        for (final event in part.measures[m].eventsOnStaff(span.staff)) {
          if (event is! Chord || !span.covers(m, event.position)) continue;
          _octaves[event] = (_octaves[event] ?? 0) + octaves;
        }
      }
    }
  }

  /// Every span of the part, in the order they are closed.
  final List<DirectionSpan> all = [];

  final Map<Direction, List<DirectionSpan>> _openedBy = {};
  final Set<Direction> _closers = {};
  final Map<MusicalEvent, int> _octaves = {};

  /// The span that [type], one of the things [direction] says, opens; or null
  /// when it opens none.
  DirectionSpan? openedBy(Direction direction, DirectionType type) {
    for (final span in _openedBy[direction] ?? const <DirectionSpan>[]) {
      if (identical(span.opening, type)) return span;
    }
    return null;
  }

  /// Whether [direction] does nothing but close spans, and so has nothing of
  /// its own to print: the end of a line is drawn with the line.
  bool onlyCloses(Direction direction) =>
      _closers.contains(direction) &&
      direction.types.every(
        (type) => switch (type) {
          OctaveShiftDirection(:final type) => type == OctaveShiftType.stop,
          BracketDirection(:final type) => type == BracketType.stop,
          WedgeDirection(:final type) => type == WedgeType.stop,
          _ => false,
        },
      );

  /// How many octaves lower than it sounds [event] is written, for the 8va
  /// and 8vb lines running over it; zero for an event under none.
  int octavesWrittenBelowSounding(MusicalEvent event) => _octaves[event] ?? 0;

  /// The same for a moment nothing is written at yet: how many octaves lower
  /// than it sounds a note put on [staff] at [position] of measure [measure]
  /// would be written.
  int octavesWrittenBelowSoundingAt(
    int measure,
    Fraction position, {
    required int staff,
  }) {
    var octaves = 0;
    for (final span in all) {
      if (span.staff != staff || !span.covers(measure, position)) continue;
      octaves += span.octavesWrittenBelowSounding;
    }
    return octaves;
  }
}
