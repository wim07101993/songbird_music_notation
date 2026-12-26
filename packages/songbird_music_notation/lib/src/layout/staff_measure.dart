import 'package:songbird_music_notation/src/layout/score_layout.dart';
import 'package:songbird_score/songbird_score.dart';

/// One measure of one staff of a part, with everything the builder needs
/// about it.
class StaffMeasure {
  StaffMeasure({
    required this.measure,
    required this.staff,
    required this.slot,
    required this.context,
    required this.isSystemStart,
    this.isSystemEnd = false,
  });

  final Measure measure;

  /// The number of the staff within its part, counted from one.
  final int staff;
  final MeasureSlot slot;

  /// The clefs, keys and time signature in force at the start of the measure.
  final MusicalContext context;

  /// Whether this measure begins a system, and so reprints the clef and key.
  final bool isSystemStart;

  /// Whether this measure ends a system, and so has no measure after it on
  /// its line for its barline to give way to.
  final bool isSystemEnd;

  /// The events of [measure] written on [staff], in the order they happen.
  ///
  /// Kept, because the builder walks them once for each thing it draws, and
  /// the measure sorts all of its events every time it is asked.
  late final List<MusicalEvent> events = measure.eventsOnStaff(staff);
}
