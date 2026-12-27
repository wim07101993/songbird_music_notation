import 'dart:math' as math;

/// How long each stroke of a dashed slur or tie is, in staff spaces.
const double _dash = 0.7;

/// The white between two strokes of a dashed curve, or two dots of a dotted
/// one, before it is evened out over the curve's length.
const double _gap = 0.45;

/// The strokes a dashed curve of [length] is broken into, or the dots of a
/// [dotted] one: how many, how long each is, and how far from the beginning
/// of one to that of the next.
({int count, double dash, double step}) dashesAlongCurve(
  double length, {
  required bool dotted,
}) {
  final stroke = dotted ? 0.0 : _dash;
  // As many strokes as fit, and then the white between them shared out so
  // that the curve begins and ends on ink: a slur whose last dash stops short
  // of its note looks as though it has been cut off.
  final count = math.max(2, ((length + _gap) / (stroke + _gap)).round());
  // Where that many do not quite fit, it is the strokes that are shortened
  // and not the white: a tie between two eighths is too short for two whole
  // dashes, and with what was left between them closed by their round ends it
  // was painted as a solid line.
  final dash = math.max(
    0.0,
    math.min(stroke, (length - (count - 1) * _gap) / count),
  );
  return (count: count, dash: dash, step: (length - dash) / (count - 1));
}
