import 'dart:math' as math;

import 'package:songbird_score/songbird_score.dart';

/// How a chord's noteheads sit around their stem.
///
/// Two notes a second apart cannot both sit on the same side of the stem, so
/// one of them moves across it — which one, and to which side, follows from
/// the stem direction. Spacing and layout both have to agree about it: the
/// room a chord asks for has to be the room it is drawn in, or a notehead
/// shifted to the left lands on whatever stands before it, which at the head
/// of a system is the clef.
class ChordShape {
  const ChordShape._({
    required this.notes,
    required this.direction,
    required this.shifted,
  });

  /// Works out where the noteheads of [chord] go, read in [clef] on a staff of
  /// [lineCount] lines. [measure] is the measure the chord is in.
  ///
  /// A grace note takes the stem of the note it decorates, so that the little
  /// note and the note it leads into point the same way. A file writes grace
  /// notes stem-up as a matter of course; above a down-stemmed chord that
  /// leaves the stem and its flags towering over the note they belong to.
  factory ChordShape.of(
    Chord chord,
    Measure measure,
    Clef clef, {
    required int lineCount,
  }) {
    final notes = chord.sortedNotes;
    var direction = _directionOf(chord, clef, lineCount);
    if (chord.isGrace) {
      for (final event in measure.events) {
        if (event is! Chord || event.isGrace) continue;
        if (event.staff != chord.staff ||
            event.voice != chord.voice ||
            event.position != chord.position) {
          continue;
        }
        direction = _directionOf(event, clef, lineCount);
        break;
      }
    }
    return ChordShape._(
      notes: notes,
      direction: direction,
      shifted: _sidesOf(notes, clef, stemUp: direction == StemDirection.up),
    );
  }

  /// The white between a notehead and a parenthesis round it.
  static const double parenthesisGap = 0.1;

  /// How big a finger number or a plucking letter is drawn, next to the size
  /// the font cuts it at. They are read at a glance, between notes, and at
  /// full size they are as heavy as the noteheads.
  static const double fingeringScale = 0.85;

  /// The white between a finger number and what it is written before: its
  /// notehead, or the accidental of a note that has one.
  static const double fingeringGap = 0.4;

  /// The chord's noteheads, low to high.
  final List<Note> notes;

  final StemDirection direction;

  /// Whether each of [notes] is drawn on the far side of the stem.
  final List<bool> shifted;

  bool get stemUp => direction == StemDirection.up;

  /// Whether a notehead is drawn a notehead's width left of the chord's own
  /// position, which is where a second goes under a down stem.
  bool get reachesLeft => !stemUp && shifted.contains(true);

  /// The same to the right, under an up stem.
  bool get reachesRight => stemUp && shifted.contains(true);

  /// Whether [chord] moves aside for another voice that sounds with it on its
  /// staff in [measure], read in [clef] on a staff of [lineCount] lines.
  static bool stepsAsideIn(
    Chord chord,
    Measure measure,
    Clef clef, {
    required int lineCount,
  }) {
    for (final event in measure.events) {
      if (event is! Chord || identical(event, chord)) continue;
      if (event.staff != chord.staff || event.voice == chord.voice) continue;
      if (event.position != chord.position) continue;
      if (event.isGrace != chord.isGrace) continue;
      if (!event.isPrinted) continue;
      if (_stepsAsideFrom(chord, event, clef, lineCount: lineCount)) {
        return true;
      }
    }
    return false;
  }

  /// Whether another voice that sounds with [chord] on its staff in
  /// [measure] has a notehead across its stem to the right, read in [clef]
  /// on a staff of [lineCount] lines.
  ///
  /// What [chord] writes past the notes of that voice, its dots when it has
  /// stepped aside for it, goes past that notehead as well.
  static bool otherVoiceReachesRightIn(
    Chord chord,
    Measure measure,
    Clef clef, {
    required int lineCount,
  }) {
    for (final event in measure.events) {
      if (event is! Chord || identical(event, chord)) continue;
      if (event.staff != chord.staff || event.voice == chord.voice) continue;
      if (event.position != chord.position) continue;
      if (event.isGrace != chord.isGrace) continue;
      if (!event.isPrinted) continue;
      if (ChordShape.of(
        event,
        measure,
        clef,
        lineCount: lineCount,
      ).reachesRight) {
        return true;
      }
    }
    return false;
  }

  /// Whether [chord] moves aside for [other], sounding at the same moment in
  /// another voice of the same staff.
  ///
  /// Two voices whose notes are a second apart cannot be written one on top of
  /// the other. One of them steps to the left: the voice with its stems down,
  /// since the up-stem voice's noteheads belong against its stems on the
  /// right, and between two voices bowed the same way the lower one. It is the
  /// same question for spacing as for drawing, and both have to answer it
  /// alike or the note steps into the measure before.
  ///
  /// The same note twice is different. Where the two voices would print the
  /// very same notehead, they print it once and each hangs its own stem from
  /// it, one up and one down: that is how a melody note that is also the top
  /// of the accompaniment is written, and two heads side by side there read
  /// as a second that is not in the music. Only a unison whose heads differ —
  /// a half note against a quarter, a dotted note against a plain one — still
  /// has to be written as two, and so has one of whole notes: it is the two
  /// stems that say one head is two voices, and a whole note has none.
  static bool _stepsAsideFrom(
    Chord chord,
    Chord other,
    Clef clef, {
    required int lineCount,
  }) {
    final mine = _positionsOf(chord, clef);
    final theirs = _positionsOf(other, clef);
    if (mine.isEmpty || theirs.isEmpty) return false;

    final myStem = _directionOf(chord, clef, lineCount) == StemDirection.up;
    final theirStem = _directionOf(other, clef, lineCount) == StemDirection.up;

    // Whether the two chords draw their heads alike and hang them from
    // opposite sides, so that a note they have in common can be one head.
    // Without a stem each there is nothing to show for the second voice.
    final type = chord.rhythm.type;
    final otherType = other.rhythm.type;
    final alike =
        (type.isFilledNotehead
            ? otherType.isFilledNotehead
            : type == otherType) &&
        chord.rhythm.dots == other.rhythm.dots &&
        chord.isCueSized == other.isCueSized &&
        type.hasStem &&
        chord.printStem &&
        other.printStem &&
        myStem != theirStem;

    var touching = false;
    var apart = false;
    for (final a in chord.notes) {
      final pitch = a.displayPitch;
      if (pitch == null || !a.printObject) continue;
      for (final b in other.notes) {
        final otherPitch = b.displayPitch;
        if (otherPitch == null || !b.printObject) continue;
        final distance =
            (clef.staffPositionOf(pitch) - clef.staffPositionOf(otherPitch))
                .abs();
        if (distance > 1) continue;
        touching = true;
        final shared =
            alike &&
            pitch == otherPitch &&
            a.notehead == b.notehead &&
            a.filledNotehead == b.filledNotehead;
        if (!shared) apart = true;
      }
    }
    if (!touching || !apart) return false;

    if (myStem != theirStem) return !myStem;

    final myLowest = mine.reduce(math.min);
    final theirLowest = theirs.reduce(math.min);
    if (myLowest != theirLowest) return myLowest < theirLowest;
    // Two voices on the same notes: the later-numbered one gives way, so that
    // the two staves of a keyboard do not both decide to move.
    return chord.voice > other.voice;
  }

  static List<int> _positionsOf(Chord chord, Clef clef) => [
    for (final note in chord.notes)
      if (note.displayPitch != null && note.printObject)
        clef.staffPositionOf(note.displayPitch!),
  ];

  static StemDirection _directionOf(Chord chord, Clef clef, int lineCount) {
    if (chord.stem != StemDirection.none) return chord.stem;
    var extreme = 0;
    var distance = -1;
    for (final note in chord.notes) {
      final pitch = note.displayPitch;
      if (pitch == null) continue;
      final position = clef.staffPositionOf(pitch);
      final away = (position - (lineCount - 1)).abs();
      if (away > distance) {
        distance = away;
        extreme = position;
      }
    }
    return extreme > (lineCount - 1) ? StemDirection.down : StemDirection.up;
  }

  static List<bool> _sidesOf(
    List<Note> ordered,
    Clef clef, {
    required bool stemUp,
  }) {
    final sides = List<bool>.filled(ordered.length, false);
    if (ordered.length < 2) return sides;
    final positions = [
      for (final note in ordered)
        if (note.displayPitch case final pitch?)
          clef.staffPositionOf(pitch)
        else
          0,
    ];
    // Reading from the stem outwards: with an up stem the lowest note is
    // against the stem, with a down stem the highest is.
    if (stemUp) {
      for (var i = 1; i < ordered.length; i++) {
        if (!sides[i - 1] && (positions[i] - positions[i - 1]).abs() == 1) {
          sides[i] = true;
        }
      }
    } else {
      for (var i = ordered.length - 2; i >= 0; i--) {
        if (!sides[i + 1] && (positions[i + 1] - positions[i]).abs() == 1) {
          sides[i] = true;
        }
      }
    }
    return sides;
  }
}
