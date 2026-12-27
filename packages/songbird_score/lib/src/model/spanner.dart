import 'package:songbird_score/src/model/event.dart';
import 'package:songbird_score/src/model/notations.dart';

/// How a slur or tie is curved.
enum LineOrientation { over, under, auto }

/// A marking that connects two events, resolved into direct references rather
/// than left as MusicXML's start/stop numbers.
///
/// Resolving them at import time is what lets the renderer draw a slur without
/// scanning forward for its partner, and lets the editor know what to delete
/// when one endpoint goes away.
abstract class Spanner {
  Spanner({
    required this.start,
    required this.end,
    this.number = 1,
  });

  /// The event the marking begins on.
  MusicalEvent start;

  /// The event it ends on.
  MusicalEvent end;

  /// Distinguishes overlapping markings of the same kind.
  int number;

  /// True once both endpoints are known.
  bool get isComplete => true;

  /// A marking like this one that runs from [start] to [end].
  Spanner copyBetween(MusicalEvent start, MusicalEvent end);
}

/// A slur joining two notes.
class Slur extends Spanner {
  Slur({
    required super.start,
    required super.end,
    super.number,
    this.orientation = LineOrientation.auto,
    this.placement,
    this.lineStyle = LineStyle.solid,
  });

  LineOrientation orientation;
  Placement? placement;

  /// Whether the curve is drawn whole or broken.
  LineStyle lineStyle;

  @override
  Slur copyBetween(MusicalEvent start, MusicalEvent end) => Slur(
    start: start,
    end: end,
    number: number,
    orientation: orientation,
    placement: placement,
    lineStyle: lineStyle,
  );
}

/// A tie between two noteheads of the same pitch.
///
/// The individual [Note]s also carry a [TieState]; this object exists so the
/// renderer can find the exact notehead a tie lands on.
class Tie extends Spanner {
  Tie({
    required super.start,
    required super.end,
    required this.startNoteIndex,
    required this.endNoteIndex,
    this.orientation = LineOrientation.auto,
    this.placement,
    this.lineStyle = LineStyle.solid,
  });

  /// Index into the starting chord's `notes`.
  final int startNoteIndex;

  /// Index into the ending chord's `notes`.
  final int endNoteIndex;

  LineOrientation orientation;

  /// Which side of the notes the file asked for, if it asked.
  Placement? placement;

  /// Whether the curve is drawn whole or broken.
  LineStyle lineStyle;

  @override
  Tie copyBetween(MusicalEvent start, MusicalEvent end) => Tie(
    start: start,
    end: end,
    startNoteIndex: startNoteIndex,
    endNoteIndex: endNoteIndex,
    orientation: orientation,
    placement: placement,
    lineStyle: lineStyle,
  )..number = number;
}

/// A hammer-on: the second of two notes on one string is sounded by a finger
/// of the stopping hand coming down on it, without the string being struck
/// again.
class HammerOn extends Spanner {
  HammerOn({
    required super.start,
    required super.end,
    required this.startNoteIndex,
    required this.endNoteIndex,
    super.number,
    this.text,
    this.placement,
  });

  /// Index into the starting chord's `notes`.
  final int startNoteIndex;

  /// Index into the ending chord's `notes`.
  final int endNoteIndex;

  /// What is written over it, `H` as a rule. Null where the file leaves
  /// that to whoever draws it.
  String? text;

  /// Which side of the notes the file asked for, if it asked.
  Placement? placement;

  @override
  HammerOn copyBetween(MusicalEvent start, MusicalEvent end) => HammerOn(
    start: start,
    end: end,
    startNoteIndex: startNoteIndex,
    endNoteIndex: endNoteIndex,
    number: number,
    text: text,
    placement: placement,
  );
}

/// A pull-off: the second of two notes on one string is sounded by a finger
/// of the stopping hand letting go of the first, without the string being
/// struck again.
class PullOff extends Spanner {
  PullOff({
    required super.start,
    required super.end,
    required this.startNoteIndex,
    required this.endNoteIndex,
    super.number,
    this.text,
    this.placement,
  });

  /// Index into the starting chord's `notes`.
  final int startNoteIndex;

  /// Index into the ending chord's `notes`.
  final int endNoteIndex;

  /// What is written over it, `P` as a rule. Null where the file leaves
  /// that to whoever draws it.
  String? text;

  /// Which side of the notes the file asked for, if it asked.
  Placement? placement;

  @override
  PullOff copyBetween(MusicalEvent start, MusicalEvent end) => PullOff(
    start: start,
    end: end,
    startNoteIndex: startNoteIndex,
    endNoteIndex: endNoteIndex,
    number: number,
    text: text,
    placement: placement,
  );
}

/// A bracketed tuplet group.
class Tuplet extends Spanner {
  Tuplet({
    required super.start,
    required super.end,
    super.number,
    this.actualNotes = 3,
    this.normalNotes = 2,
    this.bracket,
    this.showNumber = true,
    this.placement = Placement.above,
  });

  final int actualNotes;
  final int normalNotes;

  /// Whether a bracket is drawn; `null` lets the renderer decide from whether
  /// the group is fully beamed.
  bool? bracket;

  bool showNumber;
  Placement placement;

  @override
  Tuplet copyBetween(MusicalEvent start, MusicalEvent end) => Tuplet(
    start: start,
    end: end,
    number: number,
    actualNotes: actualNotes,
    normalNotes: normalNotes,
    bracket: bracket,
    showNumber: showNumber,
    placement: placement,
  );
}
