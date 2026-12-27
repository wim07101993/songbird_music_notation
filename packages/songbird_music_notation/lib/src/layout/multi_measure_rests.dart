import 'package:songbird_score/songbird_score.dart';

/// The runs of silent measures a score writes as one multi-measure rest.
///
/// A part copied out for one player does not print forty bars of rest as
/// forty bars: it prints one, with a heavy bar across it and `40` over the
/// top. The file still holds every one of those measures, and says at the
/// first of them how many are written as one.
///
/// What is hidden under such a bar is not printed at all, so a run is only
/// taken at its word as far as there is nothing in it to print — in any part,
/// since the measures of a score line up down the page. A key change four
/// bars into a rest said to be eight long ends the rest there, and the change
/// is printed where it happens.
class MultiMeasureRests {
  MultiMeasureRests(
    Score score,
  ) {
    final count = score.measureCount;
    var index = 0;
    while (index < count) {
      final declared = _declaredAt(score, index);
      var length = 1;
      if (declared >= 2 &&
          _everyPartRestsThrough(score, index) &&
          !_hasRestUnderFermata(score, index)) {
        while (length < declared &&
            index + length < count &&
            _canHide(score, index + length)) {
          length++;
        }
      }
      if (length >= 2) {
        _lengths[index] = length;
        for (var hidden = index + 1; hidden < index + length; hidden++) {
          _hidden.add(hidden);
        }
      }
      index += length;
    }
  }

  final Map<int, int> _lengths = {};
  final Set<int> _hidden = {};

  /// How many measures the multi-measure rest written in measure [index]
  /// stands for, or null when that measure is not written as one.
  int? lengthAt(int index) => _lengths[index];

  /// Whether measure [index] is not printed, being one of the measures after
  /// the first that a multi-measure rest stands for.
  bool hides(int index) => _hidden.contains(index);

  /// The longest multi-measure rest any part declares at measure [index].
  static int _declaredAt(Score score, int index) {
    var longest = 0;
    for (final part in score.parts) {
      if (index >= part.measures.length) continue;
      // In whichever block of attributes at the head of the measure says so:
      // a file may state the key in one and the rest in the next.
      for (final change in part.measures[index].attributeChanges) {
        if (!change.position.isZero) continue;
        for (final style in change.attributes.measureStyles) {
          final length = style.multipleRest ?? 0;
          if (length > longest) longest = length;
        }
      }
    }
    return longest;
  }

  /// Whether every part has measure [index] printed as a whole measure of
  /// rest: nothing in it takes time but a measure rest, or notes and rests
  /// that are hidden.
  static bool _everyPartRestsThrough(Score score, int index) {
    for (final part in score.parts) {
      if (index >= part.measures.length) continue;
      for (final event in part.measures[index].events) {
        final rests = switch (event) {
          final Rest rest => rest.isMeasureRest || !rest.printObject,
          final Chord chord => !chord.isPrinted,
          _ => true,
        };
        if (!rests) return false;
      }
    }
    return true;
  }

  /// Whether a rest of measure [index] is printed with a fermata over it, in
  /// any part.
  ///
  /// Such a measure is written out, however long the rest around it is said
  /// to be: the bar of a multi-measure rest has no place for a fermata, and
  /// the one measure the players hold is the one they have to see.
  static bool _hasRestUnderFermata(Score score, int index) {
    for (final part in score.parts) {
      if (index >= part.measures.length) continue;
      for (final event in part.measures[index].events) {
        if (event is Rest && event.printObject && event.fermatas.isNotEmpty) {
          return true;
        }
      }
    }
    return false;
  }

  /// Whether measure [index] can go unprinted under the rest of the measure
  /// before it: nothing sounds in it, and nothing is written in it or on the
  /// barline in front of it that a reader would miss.
  static bool _canHide(Score score, int index) {
    if (!_everyPartRestsThrough(score, index)) return false;
    if (_hasRestUnderFermata(score, index)) return false;
    for (final part in score.parts) {
      if (index >= part.measures.length) continue;
      final measure = part.measures[index];
      if (measure.events.any((event) => event is! Rest && event is! Chord)) {
        return false;
      }
      if (measure.leftBarline != null) return false;
      final hint = measure.printHint;
      if (hint != null && (hint.newSystem || hint.newPage)) return false;
      for (final change in measure.attributeChanges) {
        final stated = change.attributes;
        final prints =
            stated.keys.isNotEmpty ||
            stated.time != null ||
            stated.clefs.isNotEmpty ||
            stated.staves != null ||
            stated.staffDetails.isNotEmpty ||
            stated.transposes.isNotEmpty;
        if (prints) return false;
      }
      final before = part.measures[index - 1].rightBarline;
      final plain =
          before == null ||
          (before.style == BarStyle.regular &&
              before.repeat == null &&
              before.ending == null &&
              before.fermatas.isEmpty &&
              !before.segno &&
              !before.coda);
      if (!plain) return false;
    }
    return true;
  }
}
