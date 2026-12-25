import 'dart:io';

import 'package:songbird_musicxml/songbird_musicxml.dart';
import 'package:songbird_score/demo.dart';
import 'package:songbird_score/songbird_score.dart' as model;
import 'package:test/test.dart';

/// Every score that can be read is written out and read again, and the two
/// readings are compared, fact by fact.
///
/// The reader and the writer are two mappings of the same model, written at
/// different times, and nothing else keeps them in step: whatever the reader
/// learns to take in and the writer is not taught to say again is lost the
/// first time a score is saved. A test of one feature only shows that for the
/// feature it is about. This one asks it of everything at once, over scores
/// nobody wrote with this library in mind.
///
/// The official MusicXML sample set is not in this repository: the page it
/// comes from carries MakeMusic's copyright and grants permission to host the
/// files there, which is not permission to pass them on.
/// `tool/fetch_musicxml_samples.sh` puts them in `samples/`, which git ignores,
/// and the tests over them run when it finds them. The showcase is always
/// here.
void main() {
  test('the showcase is the same score after being written out and read', () {
    final showcase = buildShowcaseScore();
    final reopened = const MusicXmlReader().read(
      const MusicXmlWriter().write(showcase),
    );
    expect(_differences(_factsOf(showcase), _factsOf(reopened)), isEmpty);
  });

  final directory = _samplesDirectory();
  if (directory == null) {
    test('the MusicXML sample set is not here', () {
      // Not a failure: fetch them with tool/fetch_musicxml_samples.sh.
    }, skip: 'run tool/fetch_musicxml_samples.sh to fetch the sample set');
    return;
  }

  final files =
      directory
          .listSync()
          .whereType<File>()
          .where((file) => file.path.toLowerCase().endsWith('.musicxml'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  test('there are samples to read', () => expect(files, isNotEmpty));

  for (final file in files) {
    final name = file.uri.pathSegments.last;
    test('$name is the same score after being written out and read', () {
      // Through the bytes rather than as a string: several of these are not
      // UTF-8, and the encoding is the document's own business.
      final score = const MusicXmlReader().readBytes(file.readAsBytesSync());
      final reopened = const MusicXmlReader().read(
        const MusicXmlWriter().write(score),
      );
      expect(_differences(_factsOf(score), _factsOf(reopened)), isEmpty);
    });
  }
}

/// Where the fetched samples live, or null if they have not been fetched.
Directory? _samplesDirectory() {
  for (final path in const ['samples', '../../samples']) {
    final directory = Directory(path);
    if (directory.existsSync()) return directory;
  }
  return null;
}

/// What is in [before] and not in [after], and the other way round, a line to
/// a fact and no more of them than can be read.
List<String> _differences(List<String> before, List<String> after) {
  final counts = <String, int>{};
  for (final fact in before) {
    counts.update(fact, (count) => count + 1, ifAbsent: () => 1);
  }
  for (final fact in after) {
    counts.update(fact, (count) => count - 1, ifAbsent: () => -1);
  }
  final lost = [
    for (final MapEntry(key: fact, value: count) in counts.entries)
      if (count > 0) 'lost:   $fact',
  ]..sort();
  final gained = [
    for (final MapEntry(key: fact, value: count) in counts.entries)
      if (count < 0) 'gained: $fact',
  ]..sort();
  const shown = 12;
  return [
    ...lost.take(shown),
    if (lost.length > shown) '… and ${lost.length - shown} more lost',
    ...gained.take(shown),
    if (gained.length > shown) '… and ${gained.length - shown} more gained',
  ];
}

/// Everything the reader takes from a file into [score], a line to a fact.
///
/// The lines do not depend on the order a measure keeps its events in or a
/// chord its notes, neither of which the model promises, and name an event by
/// where it stands.
///
/// Left out, because a save cannot keep them:
///
/// * the program that wrote the file, which after a save is this one;
/// * the divisions a file counts time in, which the writer chooses afresh;
/// * the directions the model keeps only the name of, and with them the
///   staff, voice and side of a direction that has nothing else to it but
///   what it plays;
/// * the techniques the model keeps without the value a file gives them;
/// * the measure styles other than the rest of several measures, which the
///   writer leaves out on purpose;
/// * the note value of a rest that fills its measure, which is written
///   without one.
///
/// Told as one, because they are: a note that states no head and one with
/// the usual head, a measure without a print hint and one whose hint asks
/// for nothing, and a fingering listed among its chord's techniques and one
/// that only its note knows of. Each has its reason where it is done.
List<String> _factsOf(model.Score score) {
  final facts = <String>[];
  final metadata = score.metadata;
  facts
    ..add('version ${score.version}')
    ..add('work ${metadata.workTitle} / ${metadata.workNumber}')
    ..add('movement ${metadata.movementTitle} / ${metadata.movementNumber}')
    ..add('source ${metadata.source}')
    ..add('encoded ${metadata.encodingDate}')
    ..addAll([
      for (final creator in metadata.creators)
        'creator ${creator.type}: ${creator.name}',
    ])
    ..addAll([for (final rights in metadata.rights) 'rights $rights'])
    ..addAll([
      for (final MapEntry(key: name, :value) in metadata.miscellaneous.entries)
        'miscellaneous $name: $value',
    ])
    ..addAll([for (final credit in score.credits) 'credit $credit']);

  final defaults = score.defaults;
  final page = defaults.pageLayout;
  final system = defaults.systemLayout;
  facts
    ..add(
      'scaling ${defaults.scaling.millimeters} mm to '
      '${defaults.scaling.tenths} tenths',
    )
    ..add('page ${page.pageWidth} by ${page.pageHeight}')
    ..add(
      'odd margins ${page.oddMarginLeft} ${page.oddMarginRight} '
      '${page.oddMarginTop} ${page.oddMarginBottom}',
    )
    ..add(
      'even margins ${page.evenMarginLeft} ${page.evenMarginRight} '
      '${page.evenMarginTop} ${page.evenMarginBottom}',
    )
    ..add(
      'system margins ${system.leftMargin} ${system.rightMargin}, distance '
      '${system.systemDistance}, from the top ${system.topSystemDistance}',
    )
    ..add('staff distance ${defaults.staffDistance}')
    ..add(
      'fonts ${defaults.musicFont} / ${defaults.wordFont} / '
      '${defaults.lyricFont}',
    );

  for (final group in score.partGroups) {
    facts.add(
      'group ${group.number} parts ${group.startPartIndex} to '
      '${group.endPartIndex}: ${group.name} / ${group.abbreviation} '
      '${group.symbol.name} barline ${group.groupBarline}',
    );
  }

  for (final part in score.parts) {
    facts.add(
      'part ${part.id}: ${part.name} / ${part.abbreviation} shown as '
      '${part.nameDisplay} / ${part.abbreviationDisplay} printed '
      '${part.printName} / ${part.printAbbreviation}',
    );
    for (final instrument in part.instruments) {
      facts.add(
        'part ${part.id} instrument ${instrument.id}: ${instrument.name} / '
        '${instrument.abbreviation} / ${instrument.sound} from '
        '${instrument.virtualLibrary} / ${instrument.virtualName}',
      );
    }
    for (final midi in part.midiInstruments) {
      facts.add(
        'part ${part.id} midi ${midi.id}: channel ${midi.channel} program '
        '${midi.program} unpitched ${midi.unpitched} volume ${midi.volume} '
        'pan ${midi.pan} elevation ${midi.elevation} ${midi.name} '
        'bank ${midi.bank}',
      );
    }

    final names = <model.MusicalEvent, String>{};
    for (final (index, measure) in part.measures.indexed) {
      final at = '${part.id} m${index + 1}';
      facts.addAll(_factsOfMeasure(measure, at, names));
    }
    for (final spanner in part.spanners) {
      final ends = '${names[spanner.start]} to ${names[spanner.end]}';
      facts.add(switch (spanner) {
        final model.Slur slur =>
          'slur $ends: ${slur.number} ${slur.orientation.name} '
              '${slur.placement?.name} ${slur.lineStyle.name}',
        final model.Tie tie =>
          'tie $ends: '
              '${(tie.start as model.Chord).notes[tie.startNoteIndex].displayPitch}'
              ' ${tie.orientation.name} ${tie.placement?.name} '
              '${tie.lineStyle.name}',
        final model.Tuplet tuplet =>
          'tuplet $ends: ${tuplet.number} ${tuplet.actualNotes} in '
              '${tuplet.normalNotes} bracket ${tuplet.bracket} number '
              '${tuplet.showNumber} ${tuplet.placement.name}',
        _ => '${spanner.runtimeType} $ends',
      });
    }
  }
  return facts;
}

/// The facts of one measure, [at] being how the lines say where they are.
/// Each event is added to [names] under the name spanners know it by.
List<String> _factsOfMeasure(
  model.Measure measure,
  String at,
  Map<model.MusicalEvent, String> names,
) {
  final facts = <String>[];
  // A measure without a hint asks for what an empty hint asks for.
  final hint = measure.printHint ?? const model.PrintHint();
  facts
    ..add(
      '$at: number ${measure.number} implicit ${measure.implicit} '
      'non-controlling ${measure.nonControlling} width ${measure.width} '
      'long ${measure.writtenDuration}',
    )
    ..add(
      '$at print: system ${hint.newSystem} page ${hint.newPage} blank '
      '${hint.blankPage} number ${hint.pageNumber} staves '
      '${hint.staffSpacing} apart, systems ${hint.systemDistance}, from the '
      'top ${hint.topSystemDistance}',
    );

  for (final (side, barline) in [
    ('left', measure.leftBarline),
    ('right', measure.rightBarline),
  ]) {
    if (barline == null) continue;
    final repeat = barline.repeat;
    final ending = barline.ending;
    facts.add(
      '$at $side barline: ${barline.style.name} '
      // The side a barline is on is the slot it is kept in; only a barline
      // inside the measure is told apart by what it says of itself.
      'middle ${barline.location == model.BarlineLocation.middle} '
      'repeat ${repeat?.direction.name} ${repeat?.times} ${repeat?.winged} '
      'ending ${ending?.type.name} ${ending?.numbers} ${ending?.text} '
      'fermatas ${_fermatas(barline.fermatas)} segno ${barline.segno} '
      'coda ${barline.coda}',
    );
  }

  for (final change in measure.attributeChanges) {
    final attributes = change.attributes;
    final where = '$at attributes at ${change.position}';
    for (final MapEntry(key: staff, value: key) in attributes.keys.entries) {
      facts.add('$where: key of staff $staff ${key.fifths} ${key.mode.name}');
    }
    final time = attributes.time;
    if (time != null) {
      facts.add(
        '$where: time $time ${time.symbol.name} or '
        '${time.interchangeable} printed ${attributes.printTime}',
      );
    }
    if (attributes.staves != null) {
      facts.add('$where: staves ${attributes.staves}');
    }
    if (attributes.instruments != null) {
      facts.add('$where: instruments ${attributes.instruments}');
    }
    for (final MapEntry(key: staff, value: clef) in attributes.clefs.entries) {
      facts.add(
        '$where: clef of staff $staff ${clef.sign.name} ${clef.line} '
        '${clef.octaveChange}',
      );
    }
    for (final MapEntry(key: staff, value: transpose)
        in attributes.transposes.entries) {
      facts.add(
        '$where: transposition of staff $staff '
        '${transpose.interval.diatonicSteps} steps '
        '${transpose.interval.chromaticSemitones} semitones doubled '
        '${transpose.doubled}',
      );
    }
    for (final MapEntry(key: staff, value: details)
        in attributes.staffDetails.entries) {
      final tunings = [
        for (final tuning in details.tunings)
          '${tuning.line}:${tuning.step}${tuning.octave}/${tuning.alter}',
      ];
      facts.add(
        '$where: staff $staff of ${details.staffLines} lines tuned $tunings '
        'capo ${details.capo} size ${details.staffSize} frets '
        '${details.showFrets} printed ${details.printObject} spaced '
        '${details.printSpacing} type ${details.staffType}',
      );
    }
    for (final style in attributes.measureStyles) {
      // The writer leaves out every measure style but the rest of several
      // measures, on purpose: it is the one the model interprets, and the
      // others it keeps too little of to write them as they were.
      if (style.multipleRest == null) continue;
      facts.add(
        '$where: style of staff ${style.staffNumber}: rest of '
        '${style.multipleRest} measures with symbols '
        '${style.multipleRestUseSymbols}, measure repeat '
        '${style.measureRepeatType} ${style.measureRepeatSlashes}, beat '
        'repeat ${style.beatRepeatType} ${style.beatRepeatSlashes}, slashes '
        '${style.slashStart} ${style.slashType} ${style.slashDots}',
      );
    }
  }

  // Grace notes before one note all stand at its position, and what tells
  // them apart is the order they come in.
  final graceCount = <String, int>{};
  for (final event in measure.events) {
    final place = '$at at ${event.position} staff ${event.staff}';
    switch (event) {
      case final model.Chord chord:
        var name = '$place voice ${chord.voice}';
        final grace = chord.grace;
        if (grace != null) {
          final count = graceCount.update(
            name,
            (count) => count + 1,
            ifAbsent: () => 1,
          );
          name = '$name grace $count';
        }
        final notes = [for (final note in chord.sortedNotes) _note(note)];
        name =
            '$name ${chord.sortedNotes.map((n) => n.displayPitch).join('+')}';
        names[chord] = name;
        facts
          ..add(
            '$name: ${chord.rhythm} stem ${chord.stem.name} drawn '
            '${chord.printStem} beams '
            '${[for (final beam in chord.beams) '${beam.level} ${beam.state.name}']} '
            'cue ${chord.cue} size '
            '${chord.size.name} arpeggio ${chord.arpeggiate} bracket '
            '${chord.nonArpeggiate}',
          )
          ..add('$name notes: ${notes.join(' | ')}')
          ..add(
            '$name marks: '
            '${_sorted(chord.articulations.map((mark) => mark.name))} '
            '${_sorted(chord.ornaments.map((mark) => mark.name))} '
            '${_sorted([
              for (final mark in chord.technicals)
                if (_canBeWritten(mark) && !_isSaidOfOneNote(mark)) mark.name,
            ])} '
            'fermatas ${_fermatas(chord.fermatas)} tremolo '
            '${chord.tremolo?.marks} ${chord.tremolo?.kind.name}',
          );
        if (grace != null) {
          facts.add(
            '$name grace: slash ${grace.slash} steals '
            '${grace.stealTimePrevious} ${grace.stealTimeFollowing} makes '
            '${grace.makeTime}',
          );
        }
        for (final lyric in chord.lyrics) {
          facts.add(
            '$name lyric ${lyric.number}: "${lyric.text}" '
            '${lyric.syllabic.name} ${lyric.name} extend ${lyric.extend} '
            'elision ${lyric.elision} ${lyric.placement.name}',
          );
        }
      case final model.Rest rest:
        final name = '$place voice ${rest.voice} rest';
        names[rest] = name;
        facts.add(
          // The rest of a measure is drawn as a whole rest whatever value
          // it is given, and is written without one.
          '$name: ${rest.isMeasureRest ? 'the measure' : rest.rhythm} long '
          '${rest.duration} of ${rest.measureDuration} at '
          '${rest.displayPitch} fermatas '
          '${_fermatas(rest.fermatas)} cue ${rest.cue} printed '
          '${rest.printObject} spaced ${rest.printSpacing}',
        );
      case final model.Direction direction:
        final types = [
          for (final type in direction.types)
            if (type is! model.UnknownDirection) _directionType(type),
        ];
        final sound = direction.sound;
        if (types.isEmpty) {
          // All that can be written of it is what it plays, and a `<sound>`
          // on its own is at a point in time: not on a staff, in a voice or
          // on a side of either.
          if (sound != null) {
            facts.add('$at at ${event.position} sound ${_sound(sound)}');
          }
          continue;
        }
        facts.add(
          '$place voice ${direction.voice} direction '
          '${direction.placement.name}: ${types.join(' | ')}'
          '${sound == null ? '' : ' sound ${_sound(sound)}'}',
        );
      case final model.Harmony harmony:
        facts.add(
          '$place chord symbol: ${harmony.root.step.name} '
          '${harmony.root.alter} ${harmony.kind.name} "${harmony.text}" over '
          '${harmony.bass?.step.name} ${harmony.bass?.alter}',
        );
      default:
        facts.add('$place ${event.runtimeType}');
    }
  }
  return facts;
}

String _note(model.Note note) {
  final accidental = note.accidental;
  final written = accidental == null
      ? 'none'
      : '${accidental.type.name} ${accidental.cautionary} '
            '${accidental.editorial} ${accidental.parentheses} '
            '${accidental.bracket}';
  return '${note.pitch ?? 'unpitched at ${note.unpitchedPosition}'}, '
      'accidental $written, tie ${note.tie.name} drawn ${note.tied}, '
      // A note that states no head has the usual one, and one in parentheses
      // has to state a head to say so.
      'head ${(note.notehead ?? model.NoteheadShape.normal).name} filled '
      '${note.filledNotehead} in '
      'parentheses ${note.parentheses}, instrument ${note.instrumentId}, '
      'colour ${note.color}, string ${note.string} fret ${note.fret} finger '
      '${note.fingering} pluck ${note.pluck} harmonic '
      '${note.harmonic?.name}, printed ${note.printObject} spaced '
      '${note.printSpacing}';
}

/// Whether the writer can say [technical] again. Those it cannot are the ones
/// a file gives a value the model does not keep: where a hammer-on begins and
/// ends, how far a string is bent, which hole is covered.
bool _canBeWritten(model.Technical technical) => switch (technical) {
  model.Technical.hammerOn ||
  model.Technical.pullOff ||
  model.Technical.bend ||
  model.Technical.hole ||
  model.Technical.arrow ||
  model.Technical.handbell ||
  model.Technical.harmonMute => false,
  _ => true,
};

/// Whether [technical] is in a chord's list only to say that one of its notes
/// has it. The note says which finger, string or fret, and is where the
/// writer takes it from; a score built in code need not list it twice.
bool _isSaidOfOneNote(model.Technical technical) => switch (technical) {
  model.Technical.fingering ||
  model.Technical.pluck ||
  model.Technical.fret ||
  model.Technical.string ||
  model.Technical.harmonic => true,
  _ => false,
};

String _directionType(model.DirectionType type) => switch (type) {
  final model.DynamicsDirection dynamics =>
    'dynamics ${dynamics.marks.map((mark) => mark.name).join()} '
        '${dynamics.otherText}',
  final model.WordsDirection words =>
    'words "${words.text}" ${words.fontStyle} ${words.fontWeight} '
        '${words.fontSize}',
  final model.WedgeDirection wedge =>
    'wedge ${wedge.type.name} ${wedge.number} ${wedge.spread}',
  final model.MetronomeDirection metronome =>
    'metronome ${metronome.beatUnit} ${metronome.beatUnitDots} = '
        '${metronome.perMinute} ${metronome.secondBeatUnit} '
        '${metronome.secondBeatUnitDots} in parentheses '
        '${metronome.parentheses}',
  final model.OctaveShiftDirection shift =>
    'octave ${shift.type.name} ${shift.size} ${shift.number}',
  final model.BracketDirection bracket =>
    'bracket ${bracket.type.name} ${bracket.number} ${bracket.lineEnd.name} '
        '${bracket.lineStyle.name}',
  final model.PedalDirection pedal =>
    'pedal ${pedal.type.name} line ${pedal.line} sign ${pedal.sign}',
  final model.RehearsalDirection rehearsal =>
    'rehearsal "${rehearsal.text}" ${rehearsal.enclosure}',
  model.SegnoDirection() => 'segno',
  model.CodaDirection() => 'coda',
  model.UnknownDirection() => 'unknown',
};

String _sound(model.SoundInfo sound) =>
    'tempo ${sound.tempo} dynamics ${sound.dynamics} da capo ${sound.dacapo} '
    'segno ${sound.segno} dal segno ${sound.dalsegno} coda ${sound.coda} to '
    'coda ${sound.tocoda} fine ${sound.fine} forward repeat '
    '${sound.forwardRepeat} pizzicato ${sound.pizzicato}';

String _fermatas(List<model.Fermata> fermatas) => _sorted([
  for (final fermata in fermatas)
    '${fermata.shape.name} ${fermata.placement.name}',
]).toString();

List<String> _sorted(Iterable<String> names) => names.toList()..sort();
