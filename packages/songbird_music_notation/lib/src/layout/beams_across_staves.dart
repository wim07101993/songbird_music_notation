import 'package:songbird_score/songbird_score.dart';

/// The beam groups of [measure] that join chords on more than one staff, each
/// in the order it is played.
///
/// The left hand of a keyboard hands a run of sixteenths to the right, and
/// the file writes it as one voice with one beam whose notes change staff on
/// the way.
///
/// Only a voice that is one line of music has such groups. Some files number
/// the voices of each staff from one again, and then "voice 1" is two lines
/// that sound together, one on each staff: read as one, their beams would be
/// taken to run from staff to staff at every note. Two notes of a voice that
/// sound at once on different staves are what tells the two apart.
List<List<Chord>> beamGroupsAcrossStaves(Measure measure) {
  // The grace notes of a voice are beamed among themselves, between its
  // notes, and are no part of the line this is about.
  final voices = <int, List<Chord>>{};
  for (final event in measure.eventsInOrder) {
    if (event is! Chord || !event.isPrinted || event.isGrace) continue;
    (voices[event.voice] ??= []).add(event);
  }

  final groups = <List<Chord>>[];
  for (final chords in voices.values) {
    if (chords.every((chord) => chord.staff == chords.first.staff)) continue;
    final soundsOnTwoStavesAtOnce = chords.any(
      (chord) => chords.any(
        (other) =>
            other.staff != chord.staff &&
            other.position < chord.endPosition &&
            chord.position < other.endPosition,
      ),
    );
    if (soundsOnTwoStavesAtOnce) continue;

    List<Chord>? group;
    for (final chord in chords) {
      BeamState? state;
      for (final beam in chord.beams) {
        if (beam.level == 1) state = beam.state;
      }
      switch (state) {
        case null:
          break;
        case BeamState.begin:
          group = [chord];
        case BeamState.continueBeam:
        case BeamState.forwardHook:
        case BeamState.backwardHook:
          group?.add(chord);
        case BeamState.end:
          if (group == null) continue;
          group.add(chord);
          if (group.any((other) => other.staff != chord.staff)) {
            groups.add(group);
          }
          group = null;
      }
    }
  }
  return groups;
}
