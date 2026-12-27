import 'package:songbird_musicxml/src/document.dart';
import 'package:songbird_musicxml/src/dom/elements.g.dart' as dom;
import 'package:songbird_musicxml/src/dom/enums.g.dart' as dom;
import 'package:songbird_score/songbird_score.dart' as model;

/// The outcome of reading a MusicXML file.
///
/// Real-world MusicXML is frequently a little wrong — a missing duration, a
/// tie that never stops, a clef on a staff the part does not have. Reading
/// recovers from all of those, and records what it had to paper over so that
/// an application can tell the user rather than silently showing something
/// slightly different from the file.
class MusicXmlReadResult {
  MusicXmlReadResult({
    required this.score,
    required this.warnings,
  });

  final model.Score score;

  /// What the reader had to work around, in the order it was found.
  final List<String> warnings;

  bool get isClean => warnings.isEmpty;
}

/// Turns a MusicXML document into a [model.Score].
///
/// MusicXML describes a measure as a stream of notes with a cursor that
/// `<backup>` and `<forward>` move around; the model gives every event an
/// absolute position instead. Resolving that here means nothing downstream has
/// to think about the cursor, and voices that overlap become plain to see.
class MusicXmlReader {
  const MusicXmlReader({
    this.deriveBeams = false,
    this.deriveStemDirections = true,
    this.deriveAccidentals = true,
  });

  /// Recompute beams instead of trusting the file's own.
  ///
  /// Off by default: a file that carries beaming knows better than a rule of
  /// thumb does. Turn it on for files exported without beams.
  final bool deriveBeams;

  /// Fill in stem directions where the file states none.
  final bool deriveStemDirections;

  /// Fill in accidentals where the file states none.
  ///
  /// A conforming file always states them, but exporters that write only
  /// pitches are common enough to be worth handling.
  final bool deriveAccidentals;

  /// Reads MusicXML source text.
  model.Score read(String source) =>
      readDocument(MusicXmlDocument.parse(source)).score;

  /// Reads MusicXML bytes, compressed or not.
  model.Score readBytes(List<int> bytes) =>
      readDocument(MusicXmlDocument.fromBytes(bytes)).score;

  /// Reads a parsed document, reporting anything that had to be worked around.
  MusicXmlReadResult readDocument(MusicXmlDocument document) {
    final warnings = <String>[];
    final source = document.toPartwise();
    final score = model.Score(version: source.version ?? '4.0');

    _readMetadata(source, score);
    score.defaults = _readDefaults(source.defaults);
    _readPartList(source.partList, score, warnings);

    for (final domPart in source.part) {
      final part = score.partById(domPart.id);
      if (part == null) {
        warnings.add(
          'part "${domPart.id}" has music but is not in the part list; '
          'it was skipped',
        );
        continue;
      }
      _PartReader(part, warnings, this).read(domPart);
    }

    return MusicXmlReadResult(score: score, warnings: warnings);
  }

  void _readMetadata(dom.ScorePartwise source, model.Score score) {
    final metadata = score.metadata;
    metadata
      ..workTitle = source.work?.workTitle
      ..workNumber = source.work?.workNumber
      ..movementTitle = source.movementTitle
      ..movementNumber = source.movementNumber;

    final identification = source.identification;
    if (identification != null) {
      for (final creator in identification.creator) {
        metadata.creators.add(
          model.Creator(type: creator.type ?? 'composer', name: creator.value),
        );
      }
      for (final rights in identification.rights) {
        metadata.rights.add(rights.value);
      }
      metadata.source = identification.source;
      final encoding = identification.encoding;
      if (encoding != null) {
        metadata
          ..software = encoding.softwareElements.firstOrNull
          ..encodingDate = encoding.encodingDateElements.firstOrNull;
      }
    }

    for (final credit in source.credit) {
      final words = [
        for (final words in credit.creditWordsElements)
          if (words.value.trim().isNotEmpty)
            model.CreditWords(
              words.value,
              defaultX: words.defaultX,
              defaultY: words.defaultY,
              justify: words.justify?.xmlValue,
              halign: words.halign?.xmlValue,
              valign: words.valign?.xmlValue,
              fontFamily: words.fontFamily,
              fontSize: _finiteNumber(words.fontSize),
              fontWeight: words.fontWeight?.xmlValue,
              fontStyle: words.fontStyle?.xmlValue,
            ),
      ];
      if (words.isEmpty) continue;
      score.credits.add(
        model.Credit(
          // A credit that names no page is on the first.
          page: credit.page ?? 1,
          types: [
            for (final type in credit.creditTypeElements)
              if (type.trim().isNotEmpty) type.trim(),
          ],
          words: words,
        ),
      );
    }
  }

  model.ScoreDefaults _readDefaults(dom.Defaults? defaults) {
    if (defaults == null) return const model.ScoreDefaults();
    final scaling = defaults.scaling;
    final page = defaults.pageLayout;
    final system = defaults.systemLayout;
    return model.ScoreDefaults(
      scaling: scaling == null
          ? const model.Scaling()
          : model.Scaling(
              millimeters: scaling.millimeters,
              tenths: scaling.tenths,
            ),
      pageLayout: model.PageLayout(
        pageWidth: page?.pageWidth,
        pageHeight: page?.pageHeight,
        oddMarginLeft: _margin(page, odd: true)?.leftMargin,
        oddMarginRight: _margin(page, odd: true)?.rightMargin,
        oddMarginTop: _margin(page, odd: true)?.topMargin,
        oddMarginBottom: _margin(page, odd: true)?.bottomMargin,
        evenMarginLeft: _margin(page, odd: false)?.leftMargin,
        evenMarginRight: _margin(page, odd: false)?.rightMargin,
        evenMarginTop: _margin(page, odd: false)?.topMargin,
        evenMarginBottom: _margin(page, odd: false)?.bottomMargin,
      ),
      systemLayout: model.SystemLayoutDefaults(
        leftMargin: system?.systemMargins?.leftMargin,
        rightMargin: system?.systemMargins?.rightMargin,
        systemDistance: system?.systemDistance,
        topSystemDistance: system?.topSystemDistance,
      ),
      staffDistance: defaults.staffLayout
          .where((layout) => layout.number == null)
          .firstOrNull
          ?.staffDistance,
      staffDistanceByStaff: {
        for (final layout in defaults.staffLayout)
          if ((layout.number, layout.staffDistance) case (
            final number?,
            final distance?,
          ))
            number: distance,
      },
      musicFont: defaults.musicFont?.fontFamily,
      wordFont: defaults.wordFont?.fontFamily,
      lyricFont: defaults.lyricFont.firstOrNull?.fontFamily,
    );
  }

  dom.PageMargins? _margin(dom.PageLayout? layout, {required bool odd}) {
    final margins = layout?.pageMargins ?? const <dom.PageMargins>[];
    for (final margin in margins) {
      final type = margin.type;
      if (type == dom.MarginType.both) return margin;
      if (odd && type == dom.MarginType.odd) return margin;
      if (!odd && type == dom.MarginType.even) return margin;
    }
    return margins.firstOrNull;
  }

  void _readPartList(
    dom.PartList partList,
    model.Score score,
    List<String> warnings,
  ) {
    // Kept in the order they begin in, which is outermost first, and not in
    // the order they end in: of two that end on the same part the inner one
    // ends first.
    final groups = <_OpenGroup>[];
    final openGroups = <String, _OpenGroup>{};
    for (final item in partList.items) {
      final group = item.partGroup;
      if (group != null) {
        final number = group.number ?? '1';
        if (group.type == dom.StartStop.start) {
          final open = _OpenGroup(
            number: number,
            startPartIndex: score.parts.length,
            name: group.groupName?.value,
            abbreviation: group.groupAbbreviation?.value,
            symbol: _groupSymbol(group.groupSymbol?.value),
            barline: group.groupBarline?.value != dom.GroupBarlineValue.no,
          );
          groups.add(open);
          openGroups[number] = open;
        } else {
          final open = openGroups.remove(number);
          if (open == null) {
            warnings.add('part group "$number" ends without starting');
            continue;
          }
          open.endPartIndex = score.parts.length - 1;
        }
        continue;
      }

      final scorePart = item.scorePart;
      if (scorePart == null) continue;
      final part = model.Part(
        id: scorePart.id,
        name: scorePart.partNameElements.firstOrNull?.value ?? '',
        abbreviation: scorePart.partAbbreviationElements.firstOrNull?.value,
      );
      part.printName =
          scorePart.partNameElements.firstOrNull?.printObject != dom.YesNo.no;
      for (final instrument in scorePart.scoreInstrumentElements) {
        part.instruments.add(
          model.ScoreInstrument(
            id: instrument.id,
            name: instrument.instrumentName,
            abbreviation: instrument.instrumentAbbreviation,
            sound: instrument.instrumentSound,
          ),
        );
      }
      for (final midi in scorePart.midiInstrumentElements) {
        part.midiInstruments.add(
          model.MidiInstrument(
            id: midi.id,
            channel: midi.midiChannel,
            program: midi.midiProgram,
            unpitched: midi.midiUnpitched,
            volume: midi.volume,
            pan: midi.pan,
            elevation: midi.elevation,
            name: midi.midiName,
            bank: midi.midiBank,
          ),
        );
      }
      score.parts.add(part);
    }

    for (final open in openGroups.values) {
      warnings.add('part group "${open.number}" is never closed');
    }
    for (final group in groups) {
      score.partGroups.add(
        model.PartGroup(
          number: group.number,
          startPartIndex: group.startPartIndex,
          // One that is never closed runs to the last part.
          endPartIndex: group.endPartIndex ?? score.parts.length - 1,
          name: group.name,
          abbreviation: group.abbreviation,
          symbol: group.symbol,
          groupBarline: group.barline,
        ),
      );
    }
  }

  static model.GroupSymbol _groupSymbol(dom.GroupSymbolValue? value) =>
      switch (value) {
        dom.GroupSymbolValue.brace => model.GroupSymbol.brace,
        dom.GroupSymbolValue.line => model.GroupSymbol.line,
        dom.GroupSymbolValue.bracket => model.GroupSymbol.bracket,
        dom.GroupSymbolValue.square => model.GroupSymbol.square,
        _ => model.GroupSymbol.none,
      };
}

class _OpenGroup {
  _OpenGroup({
    required this.number,
    required this.startPartIndex,
    required this.name,
    required this.abbreviation,
    required this.symbol,
    required this.barline,
  });

  final String number;
  final int startPartIndex;
  final String? name;
  final String? abbreviation;
  final model.GroupSymbol symbol;
  final bool barline;

  /// The last part it holds, once the file has ended it.
  int? endPartIndex;
}

/// Reads the measures of one part.
///
/// Kept separate from [MusicXmlReader] because a part carries a lot of running
/// state — the divisions currently in force, where the cursor is, which slurs
/// are open — and threading all of it through free functions would be worse
/// than holding it in one object for the length of one part.
class _PartReader {
  _PartReader(
    this.part,
    this.warnings,
    this.options,
  );

  final model.Part part;
  final List<String> warnings;
  final MusicXmlReader options;

  /// Divisions per quarter note, as most recently declared.
  int divisions = 1;

  /// Slurs, ties and tuplets waiting for their other end, keyed by kind,
  /// number and voice.
  final Map<String, _PendingSpanner> _pending = {};

  /// Ends waiting for their beginning, keyed the same way.
  ///
  /// A part is written a voice at a time, so a slur from a note in one voice
  /// to a note in another can be closed on the page before it is opened in the
  /// file: the slur that ends on the right hand's first note begins on a left
  /// hand note written further down the same measure. Such an end waits until
  /// the measure has been read out.
  final Map<String, model.MusicalEvent> _pendingEnds = {};

  /// The beginnings and endings of slurs and tuplets read from the notes of
  /// the chord, or the rest, being read: kind, type and number. One said again
  /// on a later note of the same chord is the same one, not another.
  final Set<String> _spannerEndsOfChord = {};

  /// Noteheads waiting to be tied to, in the order they were read.
  final List<_PendingTie> _pendingTies = [];

  /// Noteheads a tie ends at that no tie had been started for when they were
  /// read. Like [_pendingEnds], they wait until the measure has been read out:
  /// the tie may start in a voice written further down.
  final List<_PendingTieEnd> _pendingTieEnds = [];

  /// Hammer-ons and pull-offs waiting for the note they end on, in the order
  /// they were read.
  final List<_OpenHammerOnOrPullOff> _openHammerOnsAndPullOffs = [];

  /// The rests of the measure being read that are taken to fill it because
  /// they are written as a whole rest of another length.
  final List<model.Rest> _wholeRestsOfAnotherLength = [];

  void read(dom.ScorePartwisePart source) {
    for (final domMeasure in source.measure) {
      part.measures.add(_readMeasure(domMeasure));
    }
    _finishSpanners();
    _applyDerivedNotation();
  }

  model.Measure _readMeasure(dom.ScorePartwisePartMeasure source) {
    final measure = model.Measure(
      number: source.number,
      implicit: source.implicit == dom.YesNo.yes,
      nonControlling: source.nonControlling == dom.YesNo.yes,
      width: source.width,
    );

    var cursor = model.Fraction.zero;
    var furthest = model.Fraction.zero;
    model.Chord? previousChord;
    var currentVoice = 1;
    var currentStaff = 1;
    // What is played without a sign for it names no voice and no staff. It
    // is of the line it is written in, and where it stands in front of the
    // first note of that line, the line is still to be read.
    final soundsBeforeTheirLine = <model.Direction>[];
    var isBeforeTheFirstNoteOfALine = true;

    for (final item in source.items) {
      final attributes = item.attributes;
      if (attributes != null) {
        // A measure may state its attributes a block at a time, the key in
        // one and the metre in the next. Blocks standing at the same point
        // are one statement, and what a measure opens with is all of them:
        // kept apart, only the first was ever drawn.
        var change = measure.attributeChanges
            .where((change) => change.position == cursor)
            .firstOrNull;
        if (change == null) {
          change = model.AttributeChange(
            position: cursor,
            attributes: model.MeasureAttributes(),
          );
          measure.attributeChanges.add(change);
        }
        _readAttributes(attributes, change.attributes);
        continue;
      }

      final note = item.note;
      if (note != null) {
        final read = _readNote(note, cursor, previousChord);
        if (read == null) continue;
        if (read.isChordMember) {
          // A <chord/> note joins the note before it rather than following it,
          // so the cursor stays where it was.
          continue;
        }
        measure.add(read.event);
        for (final sound in soundsBeforeTheirLine) {
          sound
            ..voice = read.event.voice
            ..staff = read.event.staff;
        }
        soundsBeforeTheirLine.clear();
        isBeforeTheFirstNoteOfALine = false;
        cursor = cursor + read.event.duration;
        if (cursor > furthest) furthest = cursor;
        previousChord = read.event is model.Chord
            ? read.event as model.Chord
            : null;
        currentVoice = read.event.voice;
        currentStaff = read.event.staff;
        continue;
      }

      final backup = item.backup;
      if (backup != null) {
        cursor = cursor - _duration(backup.duration);
        if (cursor.isNegative) {
          warnings.add(
            'measure ${source.number}: <backup> reaches before the start of '
            'the measure; clamped',
          );
          cursor = model.Fraction.zero;
        }
        previousChord = null;
        soundsBeforeTheirLine.clear();
        isBeforeTheFirstNoteOfALine = true;
        continue;
      }

      final forward = item.forward;
      if (forward != null) {
        cursor = cursor + _duration(forward.duration);
        if (cursor > furthest) furthest = cursor;
        currentVoice = _voiceNumber(forward.voice) ?? currentVoice;
        currentStaff = forward.staff ?? currentStaff;
        previousChord = null;
        continue;
      }

      final direction = item.direction;
      if (direction != null) {
        final event = _readDirection(
          direction,
          cursor,
          currentVoice,
          currentStaff,
        );
        if (event != null) measure.add(event);
        continue;
      }

      final harmony = item.harmony;
      if (harmony != null) {
        final event = _readHarmony(harmony, cursor, currentStaff);
        if (event != null) measure.add(event);
        continue;
      }

      final barline = item.barline;
      if (barline != null) {
        _readBarline(barline, measure);
        continue;
      }

      final print = item.print;
      if (print != null) {
        measure.printHint = model.PrintHint(
          newSystem: print.newSystem == dom.YesNo.yes,
          newPage: print.newPage == dom.YesNo.yes,
          blankPage: print.blankPage,
          pageNumber: print.pageNumber,
          staffSpacing: print.staffSpacing,
          systemDistance: print.systemLayout?.systemDistance,
          topSystemDistance: print.systemLayout?.topSystemDistance,
        );
        continue;
      }

      final sound = item.sound;
      if (sound != null) {
        // Like a direction, it may say how far from where it is written it
        // belongs.
        var position = cursor;
        for (final child in sound.items) {
          final offset = child.offset;
          if (offset != null) position = position + _duration(offset.value);
        }
        if (position.isNegative) position = model.Fraction.zero;
        final direction = model.Direction(
          position: position,
          types: const [],
          voice: currentVoice,
          staff: currentStaff,
          sound: _readSound(sound),
        );
        measure.add(direction);
        if (isBeforeTheFirstNoteOfALine) soundsBeforeTheirLine.add(direction);
      }
    }

    // A rest that fills its measure is all there is of its voice. With a
    // note beside it, a whole rest of another length was a long rest of
    // which the file only says how long it lasts, and is the rests that
    // make up that length.
    for (final rest in _wholeRestsOfAnotherLength) {
      final isAlone = !measure.events.any(
        (event) =>
            !identical(event, rest) &&
            event.voice == rest.voice &&
            (event is model.Chord || event is model.Rest),
      );
      final length = rest.measureDuration;
      if (isAlone || length == null) continue;
      final pieces = model.RhythmicDuration.decompose(length);
      if (pieces.isEmpty) continue;
      rest
        ..isMeasureRest = false
        ..measureDuration = null
        ..rhythm = pieces.first;
      var position = rest.position + pieces.first.value;
      for (final piece in pieces.skip(1)) {
        measure.add(
          model.Rest(
            position: position,
            rhythm: piece,
            voice: rest.voice,
            staff: rest.staff,
            cue: rest.cue,
            printObject: rest.printObject,
            printSpacing: rest.printSpacing,
          ),
        );
        position = position + piece.value;
      }
    }
    _wholeRestsOfAnotherLength.clear();

    _finishMeasureSpanners(measure, measureLength: furthest);
    return measure;
  }

  // ------------------------------------------------------------- attributes

  /// Reads [source] into [attributes], on top of whatever an earlier block
  /// at the same point of the measure has put there.
  void _readAttributes(
    dom.Attributes source,
    model.MeasureAttributes attributes,
  ) {
    final declaredDivisions = source.divisions;
    if (declaredDivisions != null && declaredDivisions > 0) {
      divisions = declaredDivisions.round();
      attributes.divisions = divisions;
    }
    if (source.staves != null) attributes.staves = source.staves;
    if (source.instruments != null) attributes.instruments = source.instruments;

    // A key given to every staff takes the place of the keys an earlier block
    // gave to single ones, as it does from one measure to the next.
    if (source.key.any((key) => key.number == null)) attributes.keys.clear();
    for (final key in source.key) {
      final staff = key.number ?? model.allStaves;
      attributes.keys[staff] = _readKey(key);
    }
    for (final time in source.time) {
      attributes.time = _readTime(time);
      // A file may state a metre without showing it, which is how an excerpt
      // from the middle of a movement is written.
      attributes.printTime = time.printObject != dom.YesNo.no;
    }
    for (final clef in source.clef) {
      final staff = clef.number ?? 1;
      attributes.clefs[staff] = model.Clef(
        sign: _clefSign(clef.sign),
        line: clef.line ?? _defaultClefLine(clef.sign),
        octaveChange: clef.clefOctaveChange ?? 0,
      );
    }
    for (final transpose in source.transpose) {
      final staff = transpose.number ?? model.allStaves;
      attributes.transposes[staff] = model.Transpose(
        interval:
            model.Interval(
              transpose.diatonic ?? 0,
              transpose.chromatic.round(),
            ) +
            model.Interval.octaves(transpose.octaveChange ?? 0),
        doubled: transpose.doubleValue != null,
      );
    }
    for (final details in source.staffDetails) {
      final staff = details.number ?? model.allStaves;
      attributes.staffDetails[staff] = model.StaffDetails(
        staffLines: details.staffLines ?? 5,
        tunings: [
          for (final tuning in details.staffTuning)
            model.StaffTuning(
              line: tuning.line,
              step: tuning.tuningStep.xmlValue,
              octave: tuning.tuningOctave,
              alter: tuning.tuningAlter ?? 0,
            ),
        ],
        capo: details.capo,
        staffSize: details.staffSize?.value,
        showFrets: details.showFrets?.xmlValue,
        printObject: details.printObject != dom.YesNo.no,
        printSpacing: details.printSpacing != dom.YesNo.no,
        staffType: details.staffType?.xmlValue,
      );
    }
    for (final style in source.measureStyle) {
      attributes.measureStyles.add(
        model.MeasureStyle(
          staffNumber: style.number,
          multipleRest: style.multipleRest?.value,
          multipleRestUseSymbols:
              style.multipleRest?.useSymbols == dom.YesNo.yes,
          measureRepeatSlashes: style.measureRepeat?.slashes,
          measureRepeatType: style.measureRepeat?.type.xmlValue,
          beatRepeatSlashes: style.beatRepeat?.slashes,
          beatRepeatType: style.beatRepeat?.type.xmlValue,
          slashType: style.slash?.slashType?.xmlValue,
          slashStart: style.slash?.type.xmlValue,
        ),
      );
    }
  }

  model.KeySignature _readKey(dom.Key source) {
    var fifths = 0;
    String? mode;
    for (final item in source.items) {
      if (item.fifths != null) fifths = item.fifths!;
      if (item.mode != null) mode = item.mode;
    }
    return model.KeySignature(fifths: fifths, mode: _mode(mode));
  }

  model.TimeSignature _readTime(dom.Time source) {
    final components = <model.TimeSignatureComponent>[];
    String? pendingBeats;
    for (final item in source.items) {
      if (item.beats != null) {
        pendingBeats = item.beats;
        continue;
      }
      final beatType = item.beatType;
      if (beatType != null && pendingBeats != null) {
        components.add(
          model.TimeSignatureComponent([
            for (final part in pendingBeats.split('+'))
              int.tryParse(part.trim()) ?? 4,
          ], int.tryParse(beatType.trim()) ?? 4),
        );
        pendingBeats = null;
      }
    }
    if (components.isEmpty) {
      // <senza-misura> and anything unreadable: treat the measure as free, but
      // give downstream code a length it can lay out.
      components.add(const model.TimeSignatureComponent([4], 4));
    }
    return model.TimeSignature(components, symbol: _timeSymbol(source.symbol));
  }

  // ------------------------------------------------------------------ notes

  _ReadNote? _readNote(
    dom.Note source,
    model.Fraction cursor,
    model.Chord? previousChord,
  ) {
    final isChordMember = source.chordElements.isNotEmpty;
    if (!isChordMember) _spannerEndsOfChord.clear();
    final grace = source.graceElements.firstOrNull;
    final voice = _voiceNumber(source.voiceElements.firstOrNull) ?? 1;
    final staff = source.staffElements.firstOrNull ?? 1;
    final restSource = source.restElements.firstOrNull;
    final durationValue = source.durationElements.firstOrNull;

    final rhythm = _rhythm(source, durationValue);

    if (restSource != null) {
      final length = durationValue == null ? null : _duration(durationValue);
      // Before a file could say that a rest fills its measure, it was written
      // as a whole rest, whatever the metre, that lasts as long as the
      // measure does, and many programs write it so still. A whole rest that
      // is not a whole note long can be nothing else, and taken at the length
      // of its sign it pushes what is written after it out of the measure.
      final isWholeRestOfAnotherLength =
          rhythm.type == model.NoteType.whole &&
          rhythm.dots == 0 &&
          !rhythm.isTuplet &&
          length != null &&
          length != rhythm.value;
      final rest = model.Rest(
        position: cursor,
        rhythm: rhythm,
        voice: voice,
        staff: staff,
        isMeasureRest:
            restSource.measure == dom.YesNo.yes || isWholeRestOfAnotherLength,
        measureDuration: length,
        cue: source.cueElements.isNotEmpty,
        fermatas: _readFermatas(source),
        printObject: source.printObject != dom.YesNo.no,
        printSpacing: source.printSpacing != dom.YesNo.no,
      );
      if (isWholeRestOfAnotherLength && restSource.measure != dom.YesNo.yes) {
        _wholeRestsOfAnotherLength.add(rest);
      }
      final step = restSource.displayStep;
      final octave = restSource.displayOctave;
      if (step != null && octave != null) {
        rest.displayPitch = model.Pitch(_step(step), octave);
      }
      _readTuplets(rest, rhythm, source, voice);
      return _ReadNote(rest, isChordMember: false);
    }

    // What is said of how this one note is played. A chord's notes each
    // have their own: a finger, a string, how far that string is bent.
    final technicalItems = [
      for (final notations in source.notationsElements)
        for (final item in notations.items) ...?item.technical?.items,
    ];
    final hole = technicalItems.map((item) => item.hole).nonNulls.firstOrNull;
    final arrow = technicalItems.map((item) => item.arrow).nonNulls.firstOrNull;
    final handbell = technicalItems
        .map((item) => item.handbell)
        .nonNulls
        .firstOrNull;
    final harmonMute = technicalItems
        .map((item) => item.harmonMute)
        .nonNulls
        .firstOrNull;
    final tap = technicalItems.map((item) => item.tap).nonNulls.firstOrNull;
    final otherTechnical = technicalItems
        .map((item) => item.otherTechnical)
        .nonNulls
        .firstOrNull;

    final note = model.Note(
      pitch: _readPitch(source.pitchElements.firstOrNull),
      unpitchedPosition: _readUnpitched(source.unpitchedElements.firstOrNull),
      accidental: _readAccidental(source.accidentalElements.firstOrNull),
      notehead: model.NoteheadShape.fromXmlName(
        source.noteheadElements.firstOrNull?.value.xmlValue ?? '',
      ),
      filledNotehead: switch (source.noteheadElements.firstOrNull?.filled) {
        dom.YesNo.yes => true,
        dom.YesNo.no => false,
        null => null,
      },
      parentheses:
          source.noteheadElements.firstOrNull?.parentheses == dom.YesNo.yes,
      instrumentId: source.instrumentElements.firstOrNull?.id,
      color: source.color,
      // A file may write music that is played but not seen — the realisation
      // of a roll, a voice kept for playback — and says so on the note.
      printObject: source.printObject != dom.YesNo.no,
      printSpacing: source.printSpacing != dom.YesNo.no,
      // Which string and fret, for a note that will be written as tablature.
      // They belong to the notehead rather than to the chord: a chord on a
      // guitar is one number per string.
      string: [
        for (final notations in source.notationsElements)
          for (final item in notations.items)
            ...?item.technical?.stringElements,
      ].firstOrNull?.value,
      fret: [
        for (final notations in source.notationsElements)
          for (final item in notations.items) ...?item.technical?.fretElements,
      ].firstOrNull?.value,
      // The fingers, too, are told per notehead: every note of a chord is
      // stopped by its own, and a number kept on the chord could not say
      // which note it was for.
      fingering: [
        for (final notations in source.notationsElements)
          for (final item in notations.items)
            ...?item.technical?.fingeringElements,
      ].firstOrNull?.value.trim(),
      pluck: [
        for (final notations in source.notationsElements)
          for (final item in notations.items) ...?item.technical?.pluckElements,
      ].firstOrNull?.value.trim(),
      harmonic: switch ([
        for (final notations in source.notationsElements)
          for (final item in notations.items)
            ...?item.technical?.harmonicElements,
      ].firstOrNull) {
        null => null,
        final harmonic when harmonic.natural != null => model.Harmonic.natural,
        final harmonic when harmonic.artificial != null =>
          model.Harmonic.artificial,
        _ => model.Harmonic.unspecified,
      },
      // A bend and the release after it are two elements on the one note,
      // so every one of them is kept, in the order they come.
      bends: [
        for (final item in technicalItems)
          if (item.bend case final bend?) _bend(bend),
      ],
      hole: hole == null ? null : _hole(hole),
      arrow: arrow == null ? null : _arrow(arrow),
      handbell: handbell == null ? null : _handbell(handbell.value),
      harmonMute: harmonMute == null ? null : _harmonMute(harmonMute),
      tap: tap == null
          ? null
          : model.Tap(
              text: tap.value.trim(),
              hand: switch (tap.hand) {
                dom.TapHand.left => model.Hand.left,
                dom.TapHand.right => model.Hand.right,
                null => null,
              },
            ),
      otherTechnical: otherTechnical == null
          ? null
          : model.OtherTechnical(
              text: otherTechnical.value.trim(),
              smuflGlyph: otherTechnical.smufl,
            ),
    );

    for (final tie in source.tieElements) {
      note.tie = switch ((note.tie, tie.type)) {
        (model.TieState.start, dom.StartStop.stop) ||
        (model.TieState.stop, dom.StartStop.start) => model.TieState.stopStart,
        (_, dom.StartStop.start) => model.TieState.start,
        (_, dom.StartStop.stop) => model.TieState.stop,
      };
    }

    if (isChordMember) {
      if (previousChord == null) {
        warnings.add('a <chord/> note has no preceding note; it was dropped');
        return null;
      }
      previousChord.notes.add(note);
      for (final fermata in _readFermatas(source)) {
        final alreadyThere = previousChord.fermatas.any(
          (other) =>
              other.shape == fermata.shape &&
              other.placement == fermata.placement,
        );
        if (!alreadyThere) {
          previousChord.fermatas = [...previousChord.fermatas, fermata];
        }
      }
      _readNotations(previousChord, source, voice, isChordMember: true);
      _registerTies(previousChord, note, source, voice);
      _readHammerOnsAndPullOffs(previousChord, note, technicalItems, voice);
      return _ReadNote(previousChord, isChordMember: true);
    }

    final chord = model.Chord(
      position: cursor,
      notes: [note],
      rhythm: rhythm,
      voice: voice,
      staff: staff,
      stem: _stem(source.stemElements.firstOrNull?.value),
      // "none" is a stem stated to be absent, which is not the same as a
      // stem the file says nothing about.
      printStem: source.stemElements.firstOrNull?.value != dom.StemValue.none,
      beams: _readBeams(source),
      grace: grace == null
          ? null
          : model.GraceInfo(
              slash: grace.slash == dom.YesNo.yes,
              stealTimePrevious: grace.stealTimePrevious,
              stealTimeFollowing: grace.stealTimeFollowing,
              makeTime: grace.makeTime,
            ),
      cue: source.cueElements.isNotEmpty,
      // A note can be printed small without being a cue: the size is said on
      // its <type>, and it is still played.
      size: switch (source.typeElements.firstOrNull?.size) {
        dom.SymbolSize.cue => model.NoteSize.cue,
        dom.SymbolSize.graceCue => model.NoteSize.graceCue,
        dom.SymbolSize.large => model.NoteSize.large,
        dom.SymbolSize.full || null => model.NoteSize.full,
      },
      lyrics: _readLyrics(source),
      fermatas: _readFermatas(source),
    );
    _readNotations(chord, source, voice, isChordMember: false);
    _registerTies(chord, note, source, voice);
    _readHammerOnsAndPullOffs(chord, note, technicalItems, voice);
    return _ReadNote(chord, isChordMember: false);
  }

  model.RhythmicDuration _rhythm(dom.Note source, double? durationValue) {
    final typeName = source.typeElements.firstOrNull?.value.xmlValue;
    final dots = source.dotElements.length;
    var modification = source.timeModificationElements.firstOrNull;
    if (modification != null &&
        (modification.actualNotes < 1 || modification.normalNotes < 1)) {
      // No count of notes can be none of them, and a length cannot be
      // divided by it.
      warnings.add(
        'a note is said to be one of ${modification.actualNotes} in the time '
        'of ${modification.normalNotes}; read at its plain length',
      );
      modification = null;
    }
    final timeModification = modification == null
        ? model.TimeModification.none
        : model.TimeModification(
            actualNotes: modification.actualNotes,
            normalNotes: modification.normalNotes,
          );

    final declared = typeName == null
        ? null
        : model.NoteType.fromXmlName(typeName);
    if (declared != null) {
      final written = model.RhythmicDuration(
        declared,
        dots: dots,
        timeModification: timeModification,
      );
      // The two notes of a tremolo are each written as long as both of them
      // last together, and a file is to say that they are two in the time of
      // one. Where it does not and its duration shows that it is so, it is
      // read as if it had: taken at the length of its sign, each would push
      // what follows it half its length along.
      final isOneOfTwoTremoloNotes = source.notationsElements.any(
        (notations) => notations.items.any(
          (item) =>
              item.ornaments?.items.any(
                (ornament) =>
                    ornament.tremolo?.type == dom.TremoloType.start ||
                    ornament.tremolo?.type == dom.TremoloType.stop,
              ) ??
              false,
        ),
      );
      if (isOneOfTwoTremoloNotes &&
          modification == null &&
          durationValue != null &&
          _duration(durationValue) * model.Fraction(2) == written.value) {
        return written.copyWith(
          timeModification: const model.TimeModification(
            actualNotes: 2,
            normalNotes: 1,
          ),
        );
      }
      return written;
    }

    // No <type>: infer the written value from how long the note lasts. Files
    // exported for playback rather than for printing often look like this.
    if (durationValue != null) {
      final length = _duration(durationValue);
      final written = length / timeModification.ratio;
      final candidates = model.RhythmicDuration.decompose(written);
      if (candidates.isNotEmpty) {
        return candidates.first.copyWith(timeModification: timeModification);
      }
    }
    return model.RhythmicDuration(
      model.NoteType.quarter,
      dots: dots,
      timeModification: timeModification,
    );
  }

  model.Pitch? _readPitch(dom.Pitch? source) {
    if (source == null) return null;
    return model.Pitch(
      _step(source.step),
      source.octave,
      alter: source.alter ?? 0,
    );
  }

  model.Pitch? _readUnpitched(dom.Unpitched? source) {
    if (source == null) return null;
    final step = source.displayStep;
    final octave = source.displayOctave;
    if (step == null || octave == null) {
      return const model.Pitch(model.Step.b, 4);
    }
    return model.Pitch(_step(step), octave);
  }

  model.Accidental? _readAccidental(dom.Accidental? source) {
    if (source == null) return null;
    final type = model.AccidentalType.fromXmlName(source.value.xmlValue);
    if (type == null) return null;
    return model.Accidental(
      type,
      cautionary: source.cautionary == dom.YesNo.yes,
      editorial: source.editorial == dom.YesNo.yes,
      parentheses: source.parentheses == dom.YesNo.yes,
      bracket: source.bracket == dom.YesNo.yes,
    );
  }

  List<model.Beam> _readBeams(dom.Note source) => [
    for (final beam in source.beamElements)
      model.Beam(
        level: beam.number ?? 1,
        state: switch (beam.value) {
          dom.BeamValue.begin => model.BeamState.begin,
          dom.BeamValue.end => model.BeamState.end,
          dom.BeamValue.forwardHook => model.BeamState.forwardHook,
          dom.BeamValue.backwardHook => model.BeamState.backwardHook,
          dom.BeamValue.continueValue => model.BeamState.continueBeam,
        },
      ),
  ];

  List<model.Lyric> _readLyrics(dom.Note source) {
    final lyrics = <model.Lyric>[];
    for (final lyric in source.lyricElements) {
      // The syllables sung to the note, in order. There is one unless an
      // elision says that another begins: two texts with nothing between
      // them are one syllable in two faces. Each has the sign that joins the
      // next to it, where a next one follows.
      final syllables = [model.JoinedSyllable(text: '')];
      var extend = false;
      for (final item in lyric.items) {
        final syllable = syllables.last;
        if (item.text != null) syllable.text += item.text!.value;
        if (item.syllabic != null) {
          syllable.syllabic = _syllabic(item.syllabic!);
        }
        if (item.elision != null) {
          syllable.elision = item.elision!.value;
          syllables.add(model.JoinedSyllable(text: ''));
        }
        if (item.extend != null) extend = true;
      }
      if (syllables.every((syllable) => syllable.text.isEmpty) && !extend) {
        continue;
      }
      final first = syllables.first;
      lyrics.add(
        model.Lyric(
          text: first.text,
          number: int.tryParse(lyric.number ?? '') ?? lyrics.length + 1,
          syllabic: first.syllabic,
          name: lyric.name,
          extend: extend,
          elision: first.elision,
          joinedSyllables: syllables.sublist(1),
          placement: _placement(lyric.placement) ?? model.Placement.below,
        ),
      );
    }
    return lyrics;
  }

  List<model.Fermata> _readFermatas(dom.Note source) => [
    for (final notations in source.notationsElements)
      for (final item in notations.items)
        if (item.fermata != null)
          model.Fermata(
            shape: _fermataShape(item.fermata!.value),
            placement: item.fermata!.type == dom.UprightInverted.inverted
                ? model.Placement.below
                : model.Placement.above,
          ),
  ];

  /// Reads the `<notations>` of one note of [chord] into the chord.
  ///
  /// What is said of a chord is usually written on its first note, but need
  /// not be: a slur or a staccato may hang on any of them. [isChordMember] is
  /// true for a later note, which adds only what the chord has not been told
  /// already, since some programs repeat a chord's marks on each of its
  /// notes.
  void _readNotations(
    model.Chord chord,
    dom.Note source,
    int voice, {
    required bool isChordMember,
  }) {
    final articulations = [...chord.articulations];
    final ornaments = [...chord.ornaments];
    final technicals = [...chord.technicals];

    for (final notations in source.notationsElements) {
      for (final item in notations.items) {
        final slur = item.slur;
        if (slur != null &&
            _spannerEndsOfChord.add(
              'slur:${slur.type.name}:${slur.number ?? 1}',
            )) {
          _handleSpanner(
            kind: 'slur',
            number: slur.number ?? 1,
            voice: voice,
            type: slur.type,
            event: chord,
            build: (start, end) => model.Slur(
              start: start,
              end: end,
              number: slur.number ?? 1,
              orientation: _orientation(slur.orientation),
              placement: _placement(slur.placement),
              lineStyle: _lineStyle(slur.lineType),
            ),
          );
        }

        final marks = item.articulations;
        if (marks != null) {
          for (final mark in marks.items) {
            final value = _articulation(mark.elementName);
            if (value == null) continue;
            if (isChordMember && articulations.contains(value)) continue;
            articulations.add(value);
          }
        }

        final ornamentGroup = item.ornaments;
        if (ornamentGroup != null) {
          for (final ornament in ornamentGroup.items) {
            final tremolo = ornament.tremolo;
            if (tremolo != null) {
              chord.tremolo = model.Tremolo(
                marks: tremolo.value,
                kind: switch (tremolo.type) {
                  dom.TremoloType.start => model.TremoloKind.start,
                  dom.TremoloType.stop => model.TremoloKind.stop,
                  dom.TremoloType.unmeasured => model.TremoloKind.unmeasured,
                  dom.TremoloType.single || null => model.TremoloKind.single,
                },
              );
            }
            final value = _ornament(ornament.elementName);
            if (value == null) continue;
            if (isChordMember && ornaments.contains(value)) continue;
            ornaments.add(value);
          }
        }

        final technicalGroup = item.technical;
        if (technicalGroup != null) {
          for (final technical in technicalGroup.items) {
            final value = _technical(technical.elementName);
            if (value == null) continue;
            if (isChordMember && technicals.contains(value)) continue;
            technicals.add(value);
          }
        }

        if (item.arpeggiate != null) chord.arpeggiate = true;
        if (item.nonArpeggiate != null) chord.nonArpeggiate = true;
      }
    }
    _readTuplets(chord, chord.rhythm, source, voice);

    chord.articulations = articulations;
    chord.ornaments = ornaments;
    chord.technicals = technicals;
  }

  /// Joins the tuplets that begin or end on [event], a note or a rest of
  /// [rhythm], to their other ends.
  ///
  /// A tuplet is as likely to begin or end on a rest as on a note: the first
  /// of three triplet eighths is often the silent one.
  void _readTuplets(
    model.MusicalEvent event,
    model.RhythmicDuration rhythm,
    dom.Note source,
    int voice,
  ) {
    for (final notations in source.notationsElements) {
      for (final item in notations.items) {
        final tuplet = item.tuplet;
        if (tuplet == null) continue;
        final number = tuplet.number ?? 1;
        if (!_spannerEndsOfChord.add('tuplet:${tuplet.type.name}:$number')) {
          continue;
        }
        _handleSpanner(
          kind: 'tuplet',
          number: number,
          voice: voice,
          type: switch (tuplet.type) {
            dom.StartStop.start => dom.StartStopContinue.start,
            dom.StartStop.stop => dom.StartStopContinue.stop,
          },
          event: event,
          build: (start, end) => model.Tuplet(
            start: start,
            end: end,
            number: number,
            actualNotes:
                tuplet.tupletActual?.tupletNumber?.value ??
                rhythm.timeModification.actualNotes,
            normalNotes:
                tuplet.tupletNormal?.tupletNumber?.value ??
                rhythm.timeModification.normalNotes,
            bracket: switch (tuplet.bracket) {
              dom.YesNo.yes => true,
              dom.YesNo.no => false,
              null => null,
            },
            showNumber: tuplet.showNumber != dom.ShowTuplet.none,
            placement: _placement(tuplet.placement) ?? model.Placement.above,
          ),
        );
      }
    }
  }

  /// Records a tie start, or joins one that is already open.
  ///
  /// A tie holds a pitch on, so it goes to the note of that pitch that begins
  /// where the tied one ends. That is usually in the same voice, but need not
  /// be: a chord in a measure of one voice is held on by the lower voice of
  /// the next when a second one enters there.
  ///
  /// A note without a pitch is tied like any other, a roll held over a
  /// barline, and is matched by where it is written on the staff.
  void _registerTies(
    model.Chord chord,
    model.Note note,
    dom.Note source,
    int voice,
  ) {
    if (note.displayPitch == null) return;

    final startsTie =
        note.tie == model.TieState.start ||
        note.tie == model.TieState.stopStart;
    final stopsTie =
        note.tie == model.TieState.stop || note.tie == model.TieState.stopStart;
    final tied = [
      for (final notations in source.notationsElements)
        for (final item in notations.items)
          if (item.tied != null) item.tied!,
    ];
    final drawsTie = tied.isNotEmpty;
    // A note that ends one tie and begins the next has an element for each,
    // and what is written on one of them says nothing about the other tie.
    final stopping = tied
        .where((tied) => tied.type == dom.TiedType.stop)
        .firstOrNull;
    final starting = tied
        .where((tied) => tied.type == dom.TiedType.start)
        .firstOrNull;
    final measureIndex = part.measures.length;

    if (stopsTie) {
      final end = _PendingTieEnd(
        chord,
        note,
        drawsTie,
        voice: voice,
        measureIndex: measureIndex,
        element: stopping,
      );
      final open = _openTieFor(end);
      if (open == null) {
        _pendingTieEnds.add(end);
      } else {
        _pendingTies.remove(open);
        _addTie(open, end);
      }
    }
    if (startsTie) {
      final open = _PendingTie(
        chord,
        note,
        drawsTie,
        voice: voice,
        measureIndex: measureIndex,
        orientation: starting?.orientation,
        placement: starting?.placement,
        lineType: starting?.lineType,
      );
      final end = _pendingTieEnds.where((end) => open.reaches(end)).firstOrNull;
      if (end == null) {
        // A tie of this voice and pitch that is still open will not be ended
        // by the voice any more, which has gone on to this one. Another voice
        // may yet take it over: its notes may be written further down.
        for (final earlier in _pendingTies) {
          if (earlier.voice == voice &&
              earlier.note.displayPitch!.midiNumber ==
                  note.displayPitch!.midiNumber) {
            earlier.isGivenUpByItsVoice = true;
          }
        }
        _pendingTies.add(open);
      } else {
        _pendingTieEnds.remove(end);
        _addTie(open, end);
      }
    }
  }

  /// The open tie that [end] is the other end of, if there is one.
  ///
  /// One that [end] takes over from without a gap comes first, and of those
  /// the one in its own voice. Failing that, a tie left open in its own voice
  /// is taken however far back it started, unless the voice has begun another
  /// on that pitch since.
  _PendingTie? _openTieFor(_PendingTieEnd end) {
    _PendingTie? touching;
    _PendingTie? sameVoice;
    for (final open in _pendingTies) {
      if (!open.isSamePitchAs(end)) continue;
      final isSameVoice = open.voice == end.voice;
      if (isSameVoice && !open.isGivenUpByItsVoice) sameVoice = open;
      if (open.reaches(end) && (touching == null || isSameVoice)) {
        touching = open;
      }
    }
    return touching ?? sameVoice;
  }

  void _addTie(_PendingTie open, _PendingTieEnd end) {
    open.note.tied = end.drawsTie || open.drawsTie;
    end.note.tied = open.note.tied;
    part.spanners.add(
      model.Tie(
        start: open.chord,
        end: end.chord,
        startNoteIndex: open.chord.notes.indexOf(open.note),
        endNoteIndex: end.chord.notes.indexOf(end.note),
        // Which way the file bowed it, taken from either end: the side is
        // usually written on the note the tie starts from, but a file is
        // free to write it on the one it ends at.
        orientation: _orientation(
          open.orientation ?? end.element?.orientation,
        ),
        placement: _placement(open.placement ?? end.element?.placement),
        lineStyle: _lineStyle(open.lineType ?? end.element?.lineType),
      ),
    );
  }

  /// Reads the hammer-ons and pull-offs written on [note]: one that begins
  /// there waits for its other end, and one that ends there is joined to the
  /// note it began on.
  ///
  /// An end is that of the one of its kind and number that is waiting. Where
  /// several are, it is the last to have begun on the string [note] is on.
  /// Where no string says, it is one of the chord that began one last, in
  /// its voice if any did: the first of that chord still waiting, for the
  /// notes of a chord hammered together are all numbered 1 and are ended in
  /// the order they began in. One that began earlier and was never ended
  /// stays waiting, and is reported when the part has been read.
  void _readHammerOnsAndPullOffs(
    model.Chord chord,
    model.Note note,
    List<dom.TechnicalItem> technicalItems,
    int voice,
  ) {
    for (final item in technicalItems) {
      final element = item.hammerOn ?? item.pullOff;
      if (element == null) continue;
      final isPullOff = item.pullOff != null;
      if (element.type == dom.StartStop.start) {
        _openHammerOnsAndPullOffs.add(
          _OpenHammerOnOrPullOff(
            chord,
            note,
            element,
            isPullOff: isPullOff,
            voice: voice,
          ),
        );
        continue;
      }

      final waiting = [
        for (final open in _openHammerOnsAndPullOffs)
          if (open.isPullOff == isPullOff &&
              open.element.number == element.number &&
              // One that begins on this very note is the next one along,
              // whichever of the two the file wrote first.
              !identical(open.note, note))
            open,
      ];
      final inVoice = waiting.where((open) => open.voice == voice).toList();
      final ofAnyString = inVoice.isEmpty ? waiting : inVoice;
      final open =
          waiting
              .where(
                (open) =>
                    note.string != null && open.note.string == note.string,
              )
              .lastOrNull ??
          ofAnyString
              .where((open) => identical(open.chord, ofAnyString.last.chord))
              .firstOrNull;
      if (open == null) {
        warnings.add(
          'a ${isPullOff ? 'pull-off' : 'hammer-on'} ends without starting',
        );
        continue;
      }
      _openHammerOnsAndPullOffs.remove(open);

      // What is written over it is said where it begins. An element with
      // nothing in it leaves the letter to whoever draws it.
      final text = open.element.value.trim();
      final placement = _placement(
        open.element.placement ?? element.placement,
      );
      part.spanners.add(
        isPullOff
            ? model.PullOff(
                start: open.chord,
                end: chord,
                startNoteIndex: open.chord.notes.indexOf(open.note),
                endNoteIndex: chord.notes.indexOf(note),
                number: element.number ?? 1,
                text: text.isEmpty ? null : text,
                placement: placement,
              )
            : model.HammerOn(
                start: open.chord,
                end: chord,
                startNoteIndex: open.chord.notes.indexOf(open.note),
                endNoteIndex: chord.notes.indexOf(note),
                number: element.number ?? 1,
                text: text.isEmpty ? null : text,
                placement: placement,
              ),
      );
    }
  }

  void _handleSpanner({
    required String kind,
    required int number,
    required int voice,
    required dom.StartStopContinue type,
    required model.MusicalEvent event,
    required model.Spanner Function(
      model.MusicalEvent start,
      model.MusicalEvent end,
    )
    build,
  }) {
    // A slur's number tells it apart from the slurs it overlaps, and a slur
    // may run from one voice of an instrument to another — the two hands of a
    // piano are slurred together all the time — so the voice is only a
    // tie-breaker between two of the same number, never part of the identity.
    final exact = '$kind:$number:$voice';
    switch (type) {
      case dom.StartStopContinue.start:
        // An end held from this very event is not the end of what begins on
        // it: two slurs meet here, and the one that ends is still to begin,
        // in a voice written further down.
        final waiting = identical(_pendingEnds[exact], event)
            ? null
            : _pendingEnds.remove(exact) ?? _looseEnd(kind, number);
        if (waiting != null) {
          part.spanners.add(build(event, waiting));
          return;
        }
        // Only the one it takes the place of, without what that one took
        // the place of in its turn.
        final openBefore = _pending[exact];
        _pending[exact] = _PendingSpanner(
          event,
          build,
          openBefore: openBefore == null
              ? null
              : _PendingSpanner(openBefore.start, openBefore.build),
        );
      case dom.StartStopContinue.stop:
        var open = _pending.remove(exact) ?? _looseOpen(kind, number);
        // An end on the event one of its number has just begun on is the
        // end of the one that was open before: the notes of a chord say the
        // two in either order.
        final openBefore = open?.openBefore;
        if (open != null &&
            openBefore != null &&
            identical(open.start, event)) {
          _pending[exact] = _PendingSpanner(open.start, open.build);
          open = openBefore;
        }
        if (open == null) {
          // Held for a beginning still to be read out of a later voice of the
          // same measure; anything still waiting when the measure ends is an
          // end without a beginning.
          _pendingEnds[exact] = event;
          return;
        }
        part.spanners.add(open.build(open.start, event));
      case dom.StartStopContinue.continueValue:
        break;
    }
  }

  /// An end of this kind and number held from any voice of this measure.
  model.MusicalEvent? _looseEnd(String kind, int number) {
    final prefix = '$kind:$number:';
    for (final key in _pendingEnds.keys) {
      if (!key.startsWith(prefix)) continue;
      return _pendingEnds.remove(key);
    }
    return null;
  }

  /// An open spanner of this kind and number in any voice, longest open first.
  _PendingSpanner? _looseOpen(String kind, int number) {
    final prefix = '$kind:$number:';
    for (final key in _pending.keys) {
      if (!key.startsWith(prefix)) continue;
      return _pending.remove(key);
    }
    return null;
  }

  /// Reports the ends of [measure] that never found a beginning, and notes
  /// which of the ties begun in it are held to the barline, [measureLength]
  /// from its start.
  void _finishMeasureSpanners(
    model.Measure measure, {
    required model.Fraction measureLength,
  }) {
    for (final key in _pendingEnds.keys) {
      warnings.add('a ${key.split(':').first} ends without starting');
    }
    _pendingEnds.clear();
    for (final end in _pendingTieEnds) {
      warnings.add('a tie ends on ${end.note.displayPitch} without starting');
      // The note keeps what the file said of it, as one whose tie never ends
      // does: the tie that is drawn into it, out of an ending this reading
      // does not follow, is drawn into it again when the score is written.
      end.note.tied = end.note.tied || end.drawsTie;
    }
    _pendingTieEnds.clear();
    for (final open in _pendingTies) {
      if (open.measureIndex != part.measures.length) continue;
      // A note is held to the barline when its voice sounds on until there:
      // the notes of an arpeggio are each held under the ones that follow.
      // A rest after it, or a stretch the voice leaves empty, is silence, and
      // nothing is held across that.
      var soundsUntil = open.chord.endPosition;
      for (final event in measure.eventsInOrder) {
        if (event is! model.Chord || event.voice != open.voice) continue;
        if (event.position > soundsUntil) break;
        if (event.endPosition > soundsUntil) soundsUntil = event.endPosition;
      }
      open.isHeldToBarline = soundsUntil >= measureLength;
    }
  }

  void _finishSpanners() {
    for (final entry in _pending.entries) {
      warnings.add('${entry.key.split(':').first} starts but never ends');
    }
    _pending.clear();
    // Nothing of a hammer-on or a pull-off is left on its note to write it
    // from again, as a tie leaves its state: the chord still names it among
    // its techniques, and that it was dropped is said here.
    for (final open in _openHammerOnsAndPullOffs) {
      warnings.add(
        'a ${open.isPullOff ? 'pull-off' : 'hammer-on'} starts but never ends',
      );
    }
    _openHammerOnsAndPullOffs.clear();
    for (final open in _pendingTies) {
      warnings.add('a tie starts on ${open.note.displayPitch} but never ends');
      // The note keeps what the file said of it: it may be left to ring, or
      // tied into an ending this reading does not follow, and a tie that is
      // drawn there is drawn there again when the score is written out.
      open.note.tied = open.note.tied || open.drawsTie;
    }
    _pendingTies.clear();
  }

  // ---------------------------------------------------------------- harmony

  /// Reads a chord symbol.
  ///
  /// A `<harmony>` is a list of items rather than a record with fields, since
  /// MusicXML allows a numeral or a function in place of a root; only the
  /// spelled-out kind is carried into the model, and anything else is passed
  /// over rather than guessed at.
  model.Harmony? _readHarmony(
    dom.Harmony harmony,
    model.Fraction at,
    int staff,
  ) {
    dom.Root? root;
    dom.Kind? kind;
    dom.Bass? bass;
    dom.Offset? offset;
    for (final item in harmony.items) {
      root ??= item.root;
      kind ??= item.kind;
      bass ??= item.bass;
      offset ??= item.offset;
    }
    if (root == null) {
      warnings.add('a chord symbol without a root was left out');
      return null;
    }

    model.Pitch pitchOf(dom.Step step, double? alter) =>
        model.Pitch(_step(step), 4, alter: alter ?? 0);

    // Where the symbol stands is counted from where it is written: a file puts
    // the chords over a whole-measure rest after the rest, each with how far
    // back from there it belongs.
    var position = at;
    if (offset != null) position = position + _duration(offset.value);
    if (position.isNegative) position = model.Fraction.zero;

    return model.Harmony(
      position: position,
      staff:
          harmony.items
              .map((item) => item.staff)
              .whereType<int>()
              .firstOrNull ??
          staff,
      root: pitchOf(root.rootStep.value, root.rootAlter?.value),
      kind: model.ChordKind.fromXmlName(kind?.value.xmlValue),
      text: kind?.text,
      bass: bass == null
          ? null
          : pitchOf(bass.bassStep.value, bass.bassAlter?.value),
    );
  }

  // ------------------------------------------------------------- directions

  model.Direction? _readDirection(
    dom.Direction source,
    model.Fraction cursor,
    int voice,
    int staff,
  ) {
    final types = <model.DirectionType>[];
    for (final directionType in source.directionType) {
      for (final item in directionType.items) {
        final mapped = _readDirectionType(item);
        if (mapped != null) types.add(mapped);
      }
    }
    final sound = source.sound;
    if (types.isEmpty && sound == null) return null;

    var position = cursor;
    final offset = source.offset;
    if (offset != null) position = position + _duration(offset.value);
    if (position.isNegative) position = model.Fraction.zero;

    // Without a placement in the file, the model picks the side the kind of
    // direction belongs on: a tempo mark above, a dynamic below.
    final direction = model.Direction(
      position: position,
      types: types,
      voice: _voiceNumber(source.voice) ?? voice,
      staff: source.staff ?? staff,
      sound: sound == null ? null : _readSound(sound),
    );
    final placement = _placement(source.placement);
    if (placement != null) direction.placement = placement;
    return direction;
  }

  model.DirectionType? _readDirectionType(dom.DirectionTypeItem item) {
    final dynamics = item.dynamics;
    if (dynamics != null) {
      final marks = <model.DynamicMark>[];
      String? other;
      for (final entry in dynamics.items) {
        final name = entry.elementName;
        if (name == 'other-dynamics') {
          other = entry.otherDynamics?.value;
          continue;
        }
        final mark = _dynamicMark(name);
        if (mark != null) marks.add(mark);
      }
      return model.DynamicsDirection(marks, otherText: other);
    }

    final words = item.words;
    if (words != null) {
      return model.WordsDirection(
        words.value,
        fontStyle: words.fontStyle?.xmlValue,
        fontWeight: words.fontWeight?.xmlValue,
        fontSize: _finiteNumber(words.fontSize),
      );
    }

    final wedge = item.wedge;
    if (wedge != null) {
      return model.WedgeDirection(
        switch (wedge.type) {
          dom.WedgeType.crescendo => model.WedgeType.crescendo,
          dom.WedgeType.diminuendo => model.WedgeType.diminuendo,
          dom.WedgeType.stop => model.WedgeType.stop,
          dom.WedgeType.continueValue => model.WedgeType.wedgeContinue,
        },
        number: wedge.number ?? 1,
        spread: wedge.spread,
      );
    }

    final metronome = item.metronome;
    if (metronome != null) {
      model.NoteType? beatUnit;
      var beatUnitDots = 0;
      model.NoteType? secondBeatUnit;
      var secondBeatUnitDots = 0;
      double? perMinute;
      String? perMinuteText;
      for (final entry in metronome.items) {
        if (entry.beatUnit != null) {
          final unit = model.NoteType.fromXmlName(entry.beatUnit!.xmlValue);
          if (beatUnit == null) {
            beatUnit = unit;
          } else {
            secondBeatUnit = unit;
          }
        }
        if (entry.beatUnitDot != null) {
          if (secondBeatUnit == null) {
            beatUnitDots++;
          } else {
            secondBeatUnitDots++;
          }
        }
        if (entry.perMinute != null) {
          // Not always a number: "c. 120", "132-144".
          final said = entry.perMinute!.value.trim();
          perMinute = _finiteNumber(said);
          perMinuteText = perMinute == null && said.isNotEmpty ? said : null;
        }
      }
      if (beatUnit == null) return null;
      return model.MetronomeDirection(
        beatUnit: beatUnit,
        beatUnitDots: beatUnitDots,
        perMinute: perMinute,
        perMinuteText: perMinuteText,
        secondBeatUnit: secondBeatUnit,
        secondBeatUnitDots: secondBeatUnitDots,
        parentheses: metronome.parentheses == dom.YesNo.yes,
      );
    }

    final octaveShift = item.octaveShift;
    if (octaveShift != null) {
      return model.OctaveShiftDirection(
        switch (octaveShift.type) {
          dom.UpDownStopContinue.up => model.OctaveShiftType.up,
          dom.UpDownStopContinue.down => model.OctaveShiftType.down,
          dom.UpDownStopContinue.stop => model.OctaveShiftType.stop,
          dom.UpDownStopContinue.continueValue =>
            model.OctaveShiftType.octaveContinue,
        },
        size: octaveShift.size ?? 8,
        number: octaveShift.number ?? 1,
      );
    }

    final pedal = item.pedal;
    if (pedal != null) {
      return model.PedalDirection(
        switch (pedal.type) {
          dom.PedalType.start => model.PedalType.start,
          dom.PedalType.stop => model.PedalType.stop,
          dom.PedalType.sostenuto => model.PedalType.sostenuto,
          dom.PedalType.change => model.PedalType.change,
          dom.PedalType.continueValue => model.PedalType.pedalContinue,
          dom.PedalType.discontinue => model.PedalType.discontinue,
          dom.PedalType.resume => model.PedalType.resume,
        },
        line: pedal.line == dom.YesNo.yes,
        // Left unsaid, a pedal that is drawn as a line has no sign and one
        // that is not has.
        sign: pedal.sign == null
            ? pedal.line != dom.YesNo.yes
            : pedal.sign == dom.YesNo.yes,
      );
    }

    final rehearsal = item.rehearsal;
    if (rehearsal != null) {
      return model.RehearsalDirection(
        rehearsal.value,
        enclosure: rehearsal.enclosure?.xmlValue ?? 'square',
      );
    }

    if (item.segno != null) return const model.SegnoDirection();
    if (item.coda != null) return const model.CodaDirection();

    final bracket = item.bracket;
    if (bracket != null) {
      return model.BracketDirection(
        switch (bracket.type) {
          dom.StartStopContinue.start => model.BracketType.start,
          dom.StartStopContinue.stop => model.BracketType.stop,
          dom.StartStopContinue.continueValue =>
            model.BracketType.bracketContinue,
        },
        number: bracket.number ?? 1,
        lineEnd: switch (bracket.lineEnd) {
          dom.LineEnd.up => model.LineEnd.up,
          dom.LineEnd.down => model.LineEnd.down,
          dom.LineEnd.both => model.LineEnd.both,
          dom.LineEnd.arrow => model.LineEnd.arrow,
          dom.LineEnd.none => model.LineEnd.none,
        },
        lineStyle: _lineStyle(bracket.lineType),
      );
    }

    final name = item.elementName;
    return name == null ? null : model.UnknownDirection(name);
  }

  model.SoundInfo _readSound(dom.Sound source) => model.SoundInfo(
    tempo: source.tempo,
    dynamics: source.dynamics,
    dacapo: source.dacapo == dom.YesNo.yes,
    segno: source.segno,
    dalsegno: source.dalsegno,
    coda: source.coda,
    tocoda: source.tocoda,
    fine: source.fine,
    forwardRepeat: source.forwardRepeat == dom.YesNo.yes,
    pizzicato: switch (source.pizzicato) {
      dom.YesNo.yes => true,
      dom.YesNo.no => false,
      null => null,
    },
  );

  // --------------------------------------------------------------- barlines

  void _readBarline(dom.Barline source, model.Measure measure) {
    final location = switch (source.location) {
      dom.RightLeftMiddle.left => model.BarlineLocation.left,
      dom.RightLeftMiddle.middle => model.BarlineLocation.middle,
      dom.RightLeftMiddle.right || null => model.BarlineLocation.right,
    };
    final barline = model.Barline(
      location: location,
      style: _barStyle(source.barStyle?.value),
      segno: source.segno != null,
      coda: source.coda != null,
    );

    final repeat = source.repeat;
    if (repeat != null) {
      barline.repeat = model.Repeat(
        direction: repeat.direction == dom.BackwardForward.forward
            ? model.RepeatDirection.forward
            : model.RepeatDirection.backward,
        times: repeat.times,
        winged: repeat.winged?.xmlValue,
      );
      if (source.barStyle == null) {
        barline.style = repeat.direction == dom.BackwardForward.forward
            ? model.BarStyle.heavyLight
            : model.BarStyle.lightHeavy;
      }
    }

    final ending = source.ending;
    if (ending != null) {
      barline.ending = model.Ending(
        numbers: [
          for (final part in ending.number.split(','))
            if (int.tryParse(part.trim()) != null) int.parse(part.trim()),
        ],
        type: switch (ending.type) {
          dom.StartStopDiscontinue.start => model.EndingType.start,
          dom.StartStopDiscontinue.stop => model.EndingType.stop,
          dom.StartStopDiscontinue.discontinue => model.EndingType.discontinue,
        },
        text: ending.value.isEmpty ? null : ending.value,
      );
    }

    barline.fermatas = [
      for (final fermata in source.fermata)
        model.Fermata(
          shape: _fermataShape(fermata.value),
          placement: fermata.type == dom.UprightInverted.inverted
              ? model.Placement.below
              : model.Placement.above,
        ),
    ];

    switch (location) {
      case model.BarlineLocation.left:
        measure.leftBarline = barline;
      case model.BarlineLocation.right:
      case model.BarlineLocation.middle:
        measure.rightBarline = barline;
    }
  }

  // ------------------------------------------------------------- derivation

  /// Fills in the notation a file left implicit.
  void _applyDerivedNotation() {
    final contexts = part.contextsPerMeasure();
    // A file gives a note under an 8va the pitch it sounds at, and it is
    // where the note is written, an octave lower, that turns its stem and
    // that an accidental earlier in the measure still holds for.
    final spans = options.deriveStemDirections || options.deriveAccidentals
        ? model.DirectionSpans(part)
        : null;
    // A note that is held on prints no accidental. Which notes are, the ties
    // say: one that only says it ends a tie, with no tie found to end, is
    // struck like any other and has to say what it is.
    final heldOn = {
      for (final tie in part.spanners.whereType<model.Tie>())
        if (tie.end case final model.Chord chord)
          ?chord.notes.elementAtOrNull(tie.endNoteIndex),
    };
    for (var i = 0; i < part.measures.length; i++) {
      final measure = part.measures[i];
      final context = contexts[i];
      if (options.deriveAccidentals) {
        model.AccidentalResolver.applyTo(
          measure,
          context: context,
          tiedContinuations: heldOn,
          spans: spans,
        );
      }
      if (options.deriveBeams) {
        model.Beaming.applyTo(measure, time: context.time);
      }
      if (options.deriveStemDirections) {
        for (var staff = 1; staff <= context.staffCount; staff++) {
          final chords = [
            for (final event in measure.events)
              if (event is model.Chord && event.staff == staff) event,
          ];
          // The stems the file states stand, whatever the rule of thumb
          // would have made of them: a note beside them that says nothing,
          // as a whole note cannot, leaves only its own to be worked out.
          // One that is beamed to a stated stem goes the way that stem goes.
          if (chords.every((chord) => chord.stem != model.StemDirection.none)) {
            continue;
          }
          model.Beaming.applyStemDirections(
            measure,
            clef: context.clefFor(staff),
            staff: staff,
            spans: spans,
            keepStated: true,
          );
        }
      }
    }
  }

  // ------------------------------------------------------------- conversion

  /// Converts a duration in divisions to whole notes.
  model.Fraction _duration(double durationInDivisions) {
    // Divisions can be fractional in principle; scaling by a thousand keeps
    // the arithmetic exact for anything a file actually contains.
    const scale = 1000;
    return model.Fraction(
      (durationInDivisions * scale).round(),
      divisions * 4 * scale,
    );
  }

  int? _voiceNumber(String? voice) =>
      voice == null ? null : int.tryParse(voice.trim());
}

class _ReadNote {
  _ReadNote(
    this.event, {
    required this.isChordMember,
  });

  final model.MusicalEvent event;

  /// True when the note joined the chord before it instead of starting a new
  /// event.
  final bool isChordMember;
}

class _PendingSpanner {
  _PendingSpanner(
    this.start,
    this.build, {
    this.openBefore,
  });

  final model.MusicalEvent start;
  final model.Spanner Function(model.MusicalEvent, model.MusicalEvent) build;

  /// The one of the same kind, number and voice that was still open when
  /// this one began, and whose place it took.
  final _PendingSpanner? openBefore;
}

/// A hammer-on or a pull-off that has begun and waits for the note it ends
/// on.
class _OpenHammerOnOrPullOff {
  _OpenHammerOnOrPullOff(
    this.chord,
    this.note,
    this.element, {
    required this.isPullOff,
    required this.voice,
  });

  final model.Chord chord;
  final model.Note note;

  /// The element that begins it, which says what is written over it.
  final dom.HammerOnPullOff element;

  final bool isPullOff;
  final int voice;
}

class _PendingTie {
  _PendingTie(
    this.chord,
    this.note,
    this.drawsTie, {
    required this.voice,
    required this.measureIndex,
    this.orientation,
    this.placement,
    this.lineType,
  });

  final model.Chord chord;
  final model.Note note;
  final bool drawsTie;
  final int voice;
  final int measureIndex;

  /// Which way the file bowed the tie, written on the note it starts from.
  final dom.OverUnder? orientation;
  final dom.AboveBelow? placement;

  /// Whether the file drew it whole or broken, written there too.
  final dom.LineType? lineType;

  /// Whether the note lasts until the end of its measure. Known once the
  /// measure has been read out.
  bool isHeldToBarline = false;

  /// Whether its voice has since begun another tie on the same pitch. Only a
  /// note that takes over where this one stops can end it then.
  bool isGivenUpByItsVoice = false;

  /// Whether [end] is written at the same height, which for notes that have
  /// a pitch is the same pitch.
  bool isSamePitchAs(_PendingTieEnd end) =>
      note.displayPitch!.midiNumber == end.note.displayPitch!.midiNumber;

  /// Whether [end] is the same pitch, sounding on from where this one stops.
  ///
  /// Over a barline that is the start of the next measure, for a note held
  /// until the barline. One that stops short of it is not tied to what the
  /// next measure opens with: there is silence, or other notes, in between.
  bool reaches(_PendingTieEnd end) {
    if (!isSamePitchAs(end)) return false;
    if (end.measureIndex == measureIndex) {
      return end.chord.position == chord.position + chord.duration;
    }
    return isHeldToBarline &&
        end.measureIndex == measureIndex + 1 &&
        end.chord.position.isZero;
  }
}

/// The notehead a tie ends at.
class _PendingTieEnd {
  _PendingTieEnd(
    this.chord,
    this.note,
    this.drawsTie, {
    required this.voice,
    required this.measureIndex,
    required this.element,
  });

  final model.Chord chord;
  final model.Note note;
  final bool drawsTie;
  final int voice;
  final int measureIndex;

  /// The `<tied>` it ends with, for what the file wrote on this end.
  final dom.Tied? element;
}

// ------------------------------------------------------------- enum mapping

model.Step _step(dom.Step step) => switch (step) {
  dom.Step.a => model.Step.a,
  dom.Step.b => model.Step.b,
  dom.Step.c => model.Step.c,
  dom.Step.d => model.Step.d,
  dom.Step.e => model.Step.e,
  dom.Step.f => model.Step.f,
  dom.Step.g => model.Step.g,
};

model.Mode _mode(String? mode) => switch (mode?.toLowerCase()) {
  'minor' => model.Mode.minor,
  'dorian' => model.Mode.dorian,
  'phrygian' => model.Mode.phrygian,
  'lydian' => model.Mode.lydian,
  'mixolydian' => model.Mode.mixolydian,
  'aeolian' => model.Mode.aeolian,
  'ionian' => model.Mode.ionian,
  'locrian' => model.Mode.locrian,
  'none' => model.Mode.none,
  _ => model.Mode.major,
};

model.ClefSign _clefSign(dom.ClefSign sign) => switch (sign) {
  dom.ClefSign.g => model.ClefSign.g,
  dom.ClefSign.f => model.ClefSign.f,
  dom.ClefSign.c => model.ClefSign.c,
  dom.ClefSign.percussion => model.ClefSign.percussion,
  dom.ClefSign.tAB => model.ClefSign.tab,
  dom.ClefSign.jianpu => model.ClefSign.jianpu,
  dom.ClefSign.none => model.ClefSign.none,
};

int _defaultClefLine(dom.ClefSign sign) => switch (sign) {
  dom.ClefSign.g => 2,
  dom.ClefSign.f => 4,
  dom.ClefSign.c => 3,
  _ => 3,
};

/// The number [text] writes, or nothing where it writes none or one that is
/// not finite: `1e999` is a number to a parser and no size to print at.
double? _finiteNumber(String? text) {
  final value = double.tryParse(text?.trim() ?? '');
  return value == null || !value.isFinite ? null : value;
}

model.StemDirection _stem(dom.StemValue? value) => switch (value) {
  dom.StemValue.up => model.StemDirection.up,
  dom.StemValue.down => model.StemDirection.down,
  dom.StemValue.doubleValue => model.StemDirection.double,
  dom.StemValue.none => model.StemDirection.none,
  null => model.StemDirection.none,
};

model.Placement? _placement(dom.AboveBelow? placement) => switch (placement) {
  dom.AboveBelow.above => model.Placement.above,
  dom.AboveBelow.below => model.Placement.below,
  null => null,
};

model.LineOrientation _orientation(dom.OverUnder? orientation) =>
    switch (orientation) {
      dom.OverUnder.over => model.LineOrientation.over,
      dom.OverUnder.under => model.LineOrientation.under,
      null => model.LineOrientation.auto,
    };

/// A wavy line has no counterpart on a slur or a bracket in the model, and is
/// drawn whole rather than left out.
model.LineStyle _lineStyle(dom.LineType? type) => switch (type) {
  dom.LineType.dashed => model.LineStyle.dashed,
  dom.LineType.dotted => model.LineStyle.dotted,
  dom.LineType.solid || dom.LineType.wavy || null => model.LineStyle.solid,
};

model.Syllabic _syllabic(dom.Syllabic syllabic) => switch (syllabic) {
  dom.Syllabic.single => model.Syllabic.single,
  dom.Syllabic.begin => model.Syllabic.begin,
  dom.Syllabic.end => model.Syllabic.end,
  dom.Syllabic.middle => model.Syllabic.middle,
};

model.TimeSymbol _timeSymbol(dom.TimeSymbol? symbol) => switch (symbol) {
  dom.TimeSymbol.common => model.TimeSymbol.common,
  dom.TimeSymbol.cut => model.TimeSymbol.cut,
  dom.TimeSymbol.singleNumber => model.TimeSymbol.singleNumber,
  dom.TimeSymbol.note => model.TimeSymbol.note,
  dom.TimeSymbol.dottedNote => model.TimeSymbol.dottedNote,
  dom.TimeSymbol.normal || null => model.TimeSymbol.normal,
};

model.BarStyle _barStyle(dom.BarStyle? style) => switch (style) {
  dom.BarStyle.dotted => model.BarStyle.dotted,
  dom.BarStyle.dashed => model.BarStyle.dashed,
  dom.BarStyle.heavy => model.BarStyle.heavy,
  dom.BarStyle.lightLight => model.BarStyle.lightLight,
  dom.BarStyle.lightHeavy => model.BarStyle.lightHeavy,
  dom.BarStyle.heavyLight => model.BarStyle.heavyLight,
  dom.BarStyle.heavyHeavy => model.BarStyle.heavyHeavy,
  dom.BarStyle.tick => model.BarStyle.tick,
  dom.BarStyle.short => model.BarStyle.short,
  dom.BarStyle.none => model.BarStyle.none,
  dom.BarStyle.regular || null => model.BarStyle.regular,
};

model.FermataShape _fermataShape(dom.FermataShape shape) => switch (shape) {
  dom.FermataShape.angled => model.FermataShape.angled,
  dom.FermataShape.square => model.FermataShape.square,
  dom.FermataShape.doubleAngled => model.FermataShape.doubleAngled,
  dom.FermataShape.doubleSquare => model.FermataShape.doubleSquare,
  dom.FermataShape.doubleDot => model.FermataShape.doubleDot,
  dom.FermataShape.halfCurve => model.FermataShape.halfCurve,
  dom.FermataShape.curlew => model.FermataShape.curlew,
  dom.FermataShape.normal ||
  dom.FermataShape.value => model.FermataShape.normal,
};

model.DynamicMark? _dynamicMark(String? name) {
  if (name == null) return null;
  for (final mark in model.DynamicMark.values) {
    if (mark.name == name) return mark;
  }
  return null;
}

model.Articulation? _articulation(String? name) => switch (name) {
  'accent' => model.Articulation.accent,
  'strong-accent' => model.Articulation.strongAccent,
  'staccato' => model.Articulation.staccato,
  'tenuto' => model.Articulation.tenuto,
  'detached-legato' => model.Articulation.detachedLegato,
  'staccatissimo' => model.Articulation.staccatissimo,
  'spiccato' => model.Articulation.spiccato,
  'scoop' => model.Articulation.scoop,
  'plop' => model.Articulation.plop,
  'doit' => model.Articulation.doit,
  'falloff' => model.Articulation.falloff,
  'breath-mark' => model.Articulation.breathMark,
  'caesura' => model.Articulation.caesura,
  'stress' => model.Articulation.stress,
  'unstress' => model.Articulation.unstress,
  'soft-accent' => model.Articulation.softAccent,
  'other-articulation' => model.Articulation.otherArticulation,
  _ => null,
};

model.Ornament? _ornament(String? name) => switch (name) {
  'trill-mark' => model.Ornament.trillMark,
  'turn' => model.Ornament.turn,
  'delayed-turn' => model.Ornament.delayedTurn,
  'inverted-turn' => model.Ornament.invertedTurn,
  'delayed-inverted-turn' => model.Ornament.delayedInvertedTurn,
  'vertical-turn' => model.Ornament.verticalTurn,
  'inverted-vertical-turn' => model.Ornament.invertedVerticalTurn,
  'shake' => model.Ornament.shake,
  'wavy-line' => model.Ornament.wavyLine,
  'mordent' => model.Ornament.mordent,
  'inverted-mordent' => model.Ornament.invertedMordent,
  'schleifer' => model.Ornament.schleifer,
  'haydn' => model.Ornament.haydn,
  'other-ornament' => model.Ornament.otherOrnament,
  _ => null,
};

model.Bend _bend(dom.Bend bend) => model.Bend(
  semitones: bend.bendAlter,
  preBend: bend.preBend != null,
  release: bend.release != null,
  withBar: bend.withBar?.value.trim(),
  shape: switch (bend.shape) {
    dom.BendShape.angled => model.BendShape.angled,
    dom.BendShape.curved => model.BendShape.curved,
    null => null,
  },
);

model.Hole _hole(dom.Hole hole) => model.Hole(
  openness: switch (hole.holeClosed.value) {
    dom.HoleClosedValue.yes => model.Openness.closed,
    dom.HoleClosedValue.no => model.Openness.open,
    dom.HoleClosedValue.half => model.Openness.half,
  },
  closedHalf: switch (hole.holeClosed.location) {
    dom.HoleClosedLocation.right => model.ClosedHalf.right,
    dom.HoleClosedLocation.bottom => model.ClosedHalf.bottom,
    dom.HoleClosedLocation.left => model.ClosedHalf.left,
    dom.HoleClosedLocation.top => model.ClosedHalf.top,
    null => null,
  },
  type: hole.holeType,
  shape: hole.holeShape,
);

model.HarmonMute _harmonMute(dom.HarmonMute mute) => model.HarmonMute(
  openness: switch (mute.harmonClosed.value) {
    dom.HarmonClosedValue.yes => model.Openness.closed,
    dom.HarmonClosedValue.no => model.Openness.open,
    dom.HarmonClosedValue.half => model.Openness.half,
  },
  closedHalf: switch (mute.harmonClosed.location) {
    dom.HarmonClosedLocation.right => model.ClosedHalf.right,
    dom.HarmonClosedLocation.bottom => model.ClosedHalf.bottom,
    dom.HarmonClosedLocation.left => model.ClosedHalf.left,
    dom.HarmonClosedLocation.top => model.ClosedHalf.top,
    null => null,
  },
);

/// The arrow a file writes at a note: one that goes round in a circle if it
/// says so, and one that points upwards if it does not say which way.
model.Arrow _arrow(dom.Arrow arrow) {
  final rotation = arrow.circularArrow;
  if (rotation != null) {
    return model.Arrow.circular(
      switch (rotation) {
        dom.CircularArrow.clockwise => model.ArrowRotation.clockwise,
        dom.CircularArrow.anticlockwise => model.ArrowRotation.anticlockwise,
      },
      smuflGlyph: arrow.smufl,
    );
  }
  return model.Arrow(
    direction: switch (arrow.arrowDirection) {
      dom.ArrowDirection.left => model.ArrowDirection.left,
      dom.ArrowDirection.up || null => model.ArrowDirection.up,
      dom.ArrowDirection.right => model.ArrowDirection.right,
      dom.ArrowDirection.down => model.ArrowDirection.down,
      dom.ArrowDirection.northwest => model.ArrowDirection.northwest,
      dom.ArrowDirection.northeast => model.ArrowDirection.northeast,
      dom.ArrowDirection.southeast => model.ArrowDirection.southeast,
      dom.ArrowDirection.southwest => model.ArrowDirection.southwest,
      dom.ArrowDirection.leftRight => model.ArrowDirection.leftRight,
      dom.ArrowDirection.upDown => model.ArrowDirection.upDown,
      dom.ArrowDirection.northwestSoutheast =>
        model.ArrowDirection.northwestSoutheast,
      dom.ArrowDirection.northeastSouthwest =>
        model.ArrowDirection.northeastSouthwest,
      dom.ArrowDirection.other => model.ArrowDirection.other,
    },
    style: switch (arrow.arrowStyle) {
      dom.ArrowStyle.single => model.ArrowStyle.single,
      dom.ArrowStyle.doubleValue => model.ArrowStyle.double,
      dom.ArrowStyle.filled => model.ArrowStyle.filled,
      dom.ArrowStyle.hollow => model.ArrowStyle.hollow,
      dom.ArrowStyle.paired => model.ArrowStyle.paired,
      dom.ArrowStyle.combined => model.ArrowStyle.combined,
      dom.ArrowStyle.other => model.ArrowStyle.other,
      null => null,
    },
    headOnly: arrow.arrowhead != null,
    smuflGlyph: arrow.smufl,
  );
}

model.HandbellTechnique _handbell(dom.HandbellValue value) => switch (value) {
  dom.HandbellValue.belltree => model.HandbellTechnique.belltree,
  dom.HandbellValue.damp => model.HandbellTechnique.damp,
  dom.HandbellValue.echo => model.HandbellTechnique.echo,
  dom.HandbellValue.gyro => model.HandbellTechnique.gyro,
  dom.HandbellValue.handMartellato => model.HandbellTechnique.handMartellato,
  dom.HandbellValue.malletLift => model.HandbellTechnique.malletLift,
  dom.HandbellValue.malletTable => model.HandbellTechnique.malletTable,
  dom.HandbellValue.martellato => model.HandbellTechnique.martellato,
  dom.HandbellValue.martellatoLift => model.HandbellTechnique.martellatoLift,
  dom.HandbellValue.mutedMartellato => model.HandbellTechnique.mutedMartellato,
  dom.HandbellValue.pluckLift => model.HandbellTechnique.pluckLift,
  dom.HandbellValue.swing => model.HandbellTechnique.swing,
};

model.Technical? _technical(String? name) => switch (name) {
  'up-bow' => model.Technical.upBow,
  'down-bow' => model.Technical.downBow,
  'harmonic' => model.Technical.harmonic,
  'open-string' => model.Technical.openString,
  'thumb-position' => model.Technical.thumbPosition,
  'fingering' => model.Technical.fingering,
  'pluck' => model.Technical.pluck,
  'double-tongue' => model.Technical.doubleTongue,
  'triple-tongue' => model.Technical.tripleTongue,
  'stopped' => model.Technical.stopped,
  'snap-pizzicato' => model.Technical.snapPizzicato,
  'fret' => model.Technical.fret,
  'string' => model.Technical.string,
  'hammer-on' => model.Technical.hammerOn,
  'pull-off' => model.Technical.pullOff,
  'bend' => model.Technical.bend,
  'tap' => model.Technical.tap,
  'heel' => model.Technical.heel,
  'toe' => model.Technical.toe,
  'fingernails' => model.Technical.fingernails,
  'hole' => model.Technical.hole,
  'arrow' => model.Technical.arrow,
  'handbell' => model.Technical.handbell,
  'brass-bend' => model.Technical.brassBend,
  'flip' => model.Technical.flip,
  'smear' => model.Technical.smear,
  'open' => model.Technical.open,
  'half-muted' => model.Technical.halfMuted,
  'harmon-mute' => model.Technical.harmonMute,
  'golpe' => model.Technical.golpe,
  'other-technical' => model.Technical.otherTechnical,
  _ => null,
};
