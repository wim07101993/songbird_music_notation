import 'package:songbird_musicxml/src/document.dart';
import 'package:songbird_musicxml/src/dom/elements.g.dart' as dom;
import 'package:songbird_musicxml/src/dom/enums.g.dart' as dom;
import 'package:songbird_score/songbird_score.dart' as model;

/// Turns a [model.Score] back into MusicXML.
///
/// The model gives every event an absolute position; MusicXML wants a stream
/// with a cursor. Writing puts the cursor back: each voice is written in turn,
/// with `<backup>` to return to the start of the measure and `<forward>` to
/// skip a gap.
class MusicXmlWriter {
  const MusicXmlWriter({
    this.software = 'songbird_musicxml',
  });

  /// Recorded in `<encoding><software>`, so that a file can say what made it.
  final String software;

  /// Writes [score] as MusicXML text.
  String write(model.Score score, {bool pretty = true}) =>
      MusicXmlDocument.partwise(toPartwise(score)).toXmlString(pretty: pretty);

  /// Writes [score] as a compressed `.mxl` container.
  List<int> writeCompressed(model.Score score) =>
      MusicXmlDocument.partwise(toPartwise(score)).toCompressedBytes();

  /// Builds the partwise document model for [score].
  dom.ScorePartwise toPartwise(model.Score score) => dom.ScorePartwise(
    version: score.version,
    work: score.metadata.workTitle == null && score.metadata.workNumber == null
        ? null
        : dom.Work(
            workTitle: score.metadata.workTitle,
            workNumber: score.metadata.workNumber,
          ),
    movementTitle: score.metadata.movementTitle,
    movementNumber: score.metadata.movementNumber,
    identification: _identification(score),
    defaults: _defaults(score.defaults),
    credit: [
      // With its page, what it is and where it stands. A credit of words
      // alone is one that a program reading the file can neither place nor
      // tell from the title, and that keeps it from making a title of its
      // own out of the work's name.
      for (final credit in score.credits)
        dom.Credit(
          page: credit.page,
          items: [
            for (final type in credit.types) dom.CreditItem(creditType: type),
            for (final words in credit.words)
              dom.CreditItem(
                creditWords: dom.FormattedTextId(
                  value: words.text,
                  defaultX: words.defaultX,
                  defaultY: words.defaultY,
                  justify: dom.LeftCenterRight.parse(words.justify),
                  halign: dom.LeftCenterRight.parse(words.halign),
                  valign: dom.Valign.parse(words.valign),
                  fontFamily: words.fontFamily,
                  fontSize: _PartWriter._number(words.fontSize),
                  fontWeight: dom.FontWeight.parse(words.fontWeight),
                  fontStyle: dom.FontStyle.parse(words.fontStyle),
                ),
              ),
          ],
        ),
    ],
    partList: _partList(score),
    part: [for (final part in score.parts) _writePart(part)],
  );

  dom.Identification _identification(model.Score score) => dom.Identification(
    creator: [
      for (final creator in score.metadata.creators)
        dom.TypedText(value: creator.name, type: creator.type),
    ],
    rights: [
      for (final rights in score.metadata.rights) dom.TypedText(value: rights),
    ],
    source: score.metadata.source,
    encoding: dom.Encoding(
      items: [
        dom.EncodingItem(software: software),
        if (score.metadata.encodingDate != null)
          dom.EncodingItem(encodingDate: score.metadata.encodingDate),
      ],
    ),
  );

  dom.Defaults _defaults(model.ScoreDefaults defaults) => dom.Defaults(
    scaling: dom.Scaling(
      millimeters: defaults.scaling.millimeters,
      tenths: defaults.scaling.tenths,
    ),
    pageLayout: dom.PageLayout(
      pageWidth: defaults.pageLayout.pageWidth,
      pageHeight: defaults.pageLayout.pageHeight,
      pageMargins: _pageMargins(defaults.pageLayout),
    ),
    systemLayout: dom.SystemLayout(
      // The format has no way to state one side without the other.
      systemMargins:
          defaults.systemLayout.leftMargin == null ||
              defaults.systemLayout.rightMargin == null
          ? null
          : dom.SystemMargins(
              leftMargin: defaults.systemLayout.leftMargin!,
              rightMargin: defaults.systemLayout.rightMargin!,
            ),
      systemDistance: defaults.systemLayout.systemDistance,
      topSystemDistance: defaults.systemLayout.topSystemDistance,
    ),
    staffLayout: [
      if (defaults.staffDistance != null)
        dom.StaffLayout(staffDistance: defaults.staffDistance),
      for (final MapEntry(key: staff, value: distance)
          in defaults.staffDistanceByStaff.entries)
        dom.StaffLayout(number: staff, staffDistance: distance),
    ],
    musicFont: defaults.musicFont == null
        ? null
        : dom.EmptyFont(fontFamily: defaults.musicFont),
    wordFont: defaults.wordFont == null
        ? null
        : dom.EmptyFont(fontFamily: defaults.wordFont),
    lyricFont: [
      if (defaults.lyricFont != null)
        dom.LyricFont(fontFamily: defaults.lyricFont),
    ],
  );

  /// The margins of the odd and the even pages, as one statement where they
  /// are the same. The format wants all four sides of a page or none, so a
  /// page that has only some of them stated is written without.
  List<dom.PageMargins> _pageMargins(model.PageLayout layout) {
    final odd = [
      layout.oddMarginLeft,
      layout.oddMarginRight,
      layout.oddMarginTop,
      layout.oddMarginBottom,
    ];
    final even = [
      layout.evenMarginLeft,
      layout.evenMarginRight,
      layout.evenMarginTop,
      layout.evenMarginBottom,
    ];
    final isSameOnBoth = [
      for (var side = 0; side < odd.length; side++) odd[side] == even[side],
    ].every((same) => same);
    return [
      for (final (type, [left, right, top, bottom]) in [
        if (isSameOnBoth)
          (dom.MarginType.both, odd)
        else ...[
          (dom.MarginType.odd, odd),
          (dom.MarginType.even, even),
        ],
      ])
        if (left != null && right != null && top != null && bottom != null)
          dom.PageMargins(
            type: type,
            leftMargin: left,
            rightMargin: right,
            topMargin: top,
            bottomMargin: bottom,
          ),
    ];
  }

  dom.PartList _partList(model.Score score) {
    final items = <dom.PartListItem>[];
    for (var index = 0; index < score.parts.length; index++) {
      for (final group in score.partGroups) {
        if (group.startPartIndex == index) {
          items.add(
            dom.PartListItem(
              partGroup: dom.PartGroup(
                type: dom.StartStop.start,
                number: group.number,
                groupName: group.name == null
                    ? null
                    : dom.GroupName(value: group.name!),
                groupAbbreviation: group.abbreviation == null
                    ? null
                    : dom.GroupName(value: group.abbreviation!),
                groupSymbol: dom.GroupSymbol(
                  value: switch (group.symbol) {
                    model.GroupSymbol.brace => dom.GroupSymbolValue.brace,
                    model.GroupSymbol.line => dom.GroupSymbolValue.line,
                    model.GroupSymbol.square => dom.GroupSymbolValue.square,
                    model.GroupSymbol.bracket => dom.GroupSymbolValue.bracket,
                    model.GroupSymbol.none => dom.GroupSymbolValue.none,
                  },
                ),
                groupBarline: dom.GroupBarline(
                  value: group.groupBarline
                      ? dom.GroupBarlineValue.yes
                      : dom.GroupBarlineValue.no,
                ),
              ),
            ),
          );
        }
      }

      final part = score.parts[index];
      items.add(
        dom.PartListItem(
          scorePart: dom.ScorePart(
            id: part.id,
            items: [
              dom.ScorePartItem(
                partName: dom.PartName(
                  value: part.name,
                  printObject: part.printName ? null : dom.YesNo.no,
                ),
              ),
              if (part.abbreviation != null)
                dom.ScorePartItem(
                  partAbbreviation: dom.PartName(value: part.abbreviation!),
                ),
              for (final instrument in part.instruments)
                dom.ScorePartItem(
                  scoreInstrument: dom.ScoreInstrument(
                    id: instrument.id,
                    instrumentName: instrument.name,
                    instrumentAbbreviation: instrument.abbreviation,
                    instrumentSound: instrument.sound,
                  ),
                ),
              for (final midi in part.midiInstruments)
                dom.ScorePartItem(
                  midiInstrument: dom.MidiInstrument(
                    id: midi.id,
                    midiChannel: midi.channel,
                    midiProgram: midi.program,
                    midiUnpitched: midi.unpitched,
                    midiName: midi.name,
                    midiBank: midi.bank,
                    volume: midi.volume,
                    pan: midi.pan,
                    elevation: midi.elevation,
                  ),
                ),
            ],
          ),
        ),
      );

      for (final group in score.partGroups.reversed) {
        if (group.endPartIndex == index) {
          items.add(
            dom.PartListItem(
              partGroup: dom.PartGroup(
                type: dom.StartStop.stop,
                number: group.number,
              ),
            ),
          );
        }
      }
    }
    return dom.PartList(items: items);
  }

  dom.ScorePartwisePart _writePart(model.Part part) {
    final divisions = _divisionsFor(part);
    final writer = _PartWriter(part, divisions);
    return dom.ScorePartwisePart(id: part.id, measure: writer.write());
  }

  /// The smallest number of divisions per quarter note that makes every
  /// duration in [part] a whole number.
  ///
  /// MusicXML counts time in integers, so a part containing triplet eighths
  /// needs at least 6 divisions per quarter and one with sixteenth-note
  /// quintuplets needs 20.
  static int _divisionsFor(model.Part part) {
    var divisions = 1;
    void require(model.Fraction value) {
      if (value.isZero) return;
      final denominator = value.denominator;
      final needed = denominator ~/ _gcd(denominator, 4);
      divisions = divisions ~/ _gcd(divisions, needed) * needed;
    }

    for (final measure in part.measures) {
      for (final event in measure.events) {
        require(event.duration);
        require(event.position);
      }
    }
    // Keep the number sane for files with unusual nesting; anything beyond
    // this is more likely a rounding artefact than real music.
    return divisions.clamp(1, 30240);
  }

  static int _gcd(int a, int b) {
    var left = a;
    var right = b;
    while (right != 0) {
      final remainder = left % right;
      left = right;
      right = remainder;
    }
    return left == 0 ? 1 : left;
  }
}

/// Writes the measures of one part.
class _PartWriter {
  _PartWriter(
    this.part,
    this.divisions,
  ) {
    for (final spanner in part.spanners) {
      _startsAt.putIfAbsent(spanner.start, () => []).add(spanner);
      _endsAt.putIfAbsent(spanner.end, () => []).add(spanner);
    }
  }

  final model.Part part;

  /// Divisions per quarter note used throughout this part.
  final int divisions;

  final Map<model.MusicalEvent, List<model.Spanner>> _startsAt = {};
  final Map<model.MusicalEvent, List<model.Spanner>> _endsAt = {};

  /// The number each slur is written with of which one end has been written
  /// and the other is still to come.
  final Map<model.Slur, int> _numbersOfHalfWrittenSlurs = {};

  List<dom.ScorePartwisePartMeasure> write() {
    final measures = <dom.ScorePartwisePartMeasure>[];
    for (var index = 0; index < part.measures.length; index++) {
      measures.add(_writeMeasure(part.measures[index], first: index == 0));
    }
    return measures;
  }

  dom.ScorePartwisePartMeasure _writeMeasure(
    model.Measure measure, {
    required bool first,
  }) {
    final items = <dom.MusicDataItem>[];

    final hint = measure.printHint;
    if (hint != null) {
      // The distances are stated on their own as often as with a break: the
      // first measure of a score gives the place of its first system.
      final hasDistances =
          hint.systemDistance != null || hint.topSystemDistance != null;
      if (!hint.isEmpty ||
          hint.pageNumber != null ||
          hint.staffSpacing != null ||
          hasDistances) {
        items.add(
          dom.MusicDataItem(
            print: dom.Print(
              systemLayout: hasDistances
                  ? dom.SystemLayout(
                      systemDistance: hint.systemDistance,
                      topSystemDistance: hint.topSystemDistance,
                    )
                  : null,
              staffSpacing: hint.staffSpacing,
              newSystem: hint.newSystem ? dom.YesNo.yes : null,
              newPage: hint.newPage ? dom.YesNo.yes : null,
              blankPage: hint.blankPage,
              pageNumber: hint.pageNumber,
            ),
          ),
        );
      }
    }

    // The first measure always states divisions, even when the source did not,
    // because everything after it is measured in them.
    final opening = measure.attributesOrNull;
    if (first || (opening != null && !opening.isEmpty)) {
      items.add(
        dom.MusicDataItem(
          attributes: _writeAttributes(
            opening ?? model.MeasureAttributes(),
            includeDivisions: first,
          ),
        ),
      );
    }

    if (measure.leftBarline != null) {
      items.add(
        dom.MusicDataItem(
          barline: _writeBarline(
            measure.leftBarline!,
            location: dom.RightLeftMiddle.left,
          ),
        ),
      );
    }

    final laterChanges = [
      for (final change in measure.attributeChanges)
        if (!change.position.isZero) change,
    ]..sort((a, b) => a.position.compareTo(b.position));

    // A measure that holds nothing is still a line to write: the changes
    // that fall inside it are written along the first line, and without one
    // they would be left out.
    final groups = _voiceGroups(measure);
    if (groups.isEmpty) groups.add(_VoiceGroup(1, 1));
    var cursor = model.Fraction.zero;
    var pendingChanges = [...laterChanges];

    for (var groupIndex = 0; groupIndex < groups.length; groupIndex++) {
      final group = groups[groupIndex];

      if (!cursor.isZero) {
        items.add(
          dom.MusicDataItem(backup: dom.Backup(duration: _divisions(cursor))),
        );
        cursor = model.Fraction.zero;
      }

      for (final event in group.events) {
        // Mid-measure attribute changes are written once, along the first
        // line, each before the first thing of that line that comes at or
        // after it. That may be back inside the note the line has just
        // written: a change under a note that is still sounding.
        if (groupIndex == 0) {
          while (pendingChanges.isNotEmpty &&
              pendingChanges.first.position <= event.position) {
            final change = pendingChanges.removeAt(0);
            if (change.position < cursor) {
              items.add(
                dom.MusicDataItem(
                  backup: dom.Backup(
                    duration: _divisions(cursor - change.position),
                  ),
                ),
              );
            } else if (change.position > cursor) {
              items.add(
                dom.MusicDataItem(
                  forward: dom.Forward(
                    duration: _divisions(change.position - cursor),
                  ),
                ),
              );
            }
            cursor = change.position;
            items.add(
              dom.MusicDataItem(
                attributes: _writeAttributes(
                  change.attributes,
                  includeDivisions: false,
                ),
              ),
            );
          }
        }

        // A note or a rest that begins before the one written last has
        // ended: a second line under the same voice number, or a note that
        // was made longer than the room it had. It is written from where it
        // begins, not from where the cursor was left.
        if (event.position < cursor &&
            (event is model.Chord || event is model.Rest)) {
          items.add(
            dom.MusicDataItem(
              backup: dom.Backup(
                duration: _divisions(cursor - event.position),
              ),
            ),
          );
          cursor = event.position;
        }
        if (event.position > cursor) {
          items.add(
            dom.MusicDataItem(
              forward: dom.Forward(
                duration: _divisions(event.position - cursor),
                voice: '${group.voice}',
                staff: event.staff,
              ),
            ),
          );
          cursor = event.position;
        }

        switch (event) {
          case final model.Chord chord:
            items.addAll(_writeChord(chord));
          case final model.Rest rest:
            items.add(dom.MusicDataItem(note: _writeRest(rest)));
          case final model.Direction direction:
            final written = _writeDirection(
              direction,
              offset: _offsetFrom(cursor, event),
            );
            if (written != null) items.add(written);
          case final model.Harmony harmony:
            items.add(
              dom.MusicDataItem(
                harmony: _writeHarmony(
                  harmony,
                  offset: _offsetFrom(cursor, event),
                ),
              ),
            );
          default:
            continue;
        }
        cursor = cursor + event.duration;
      }

      if (groupIndex == 0) {
        // The changes the first line has nothing at or after: under its last
        // note, or past it. Each is written where it stands, which may be
        // back inside that note.
        for (final change in pendingChanges) {
          if (change.position < cursor) {
            items.add(
              dom.MusicDataItem(
                backup: dom.Backup(
                  duration: _divisions(cursor - change.position),
                ),
              ),
            );
          } else if (change.position > cursor) {
            items.add(
              dom.MusicDataItem(
                forward: dom.Forward(
                  duration: _divisions(change.position - cursor),
                ),
              ),
            );
          }
          cursor = change.position;
          items.add(
            dom.MusicDataItem(
              attributes: _writeAttributes(
                change.attributes,
                includeDivisions: false,
              ),
            ),
          );
        }
        pendingChanges = [];
      }
    }

    if (measure.rightBarline != null) {
      items.add(
        dom.MusicDataItem(
          barline: _writeBarline(
            measure.rightBarline!,
            // One that stands inside the measure is kept in this slot too,
            // and only its own location says so.
            location:
                measure.rightBarline!.location == model.BarlineLocation.middle
                ? dom.RightLeftMiddle.middle
                : dom.RightLeftMiddle.right,
          ),
        ),
      );
    }

    return dom.ScorePartwisePartMeasure(
      number: measure.number,
      items: items,
      implicit: measure.implicit ? dom.YesNo.yes : null,
      nonControlling: measure.nonControlling ? dom.YesNo.yes : null,
      width: measure.width,
    );
  }

  /// How far before [cursor] a mark belongs that stands over the middle of the
  /// note or rest just written, or nothing for one that stands at the cursor.
  dom.Offset? _offsetFrom(model.Fraction cursor, model.MusicalEvent event) =>
      event.position < cursor
      ? dom.Offset(value: _divisions(event.position - cursor))
      : null;

  /// The events of a measure split into the lines it is written as, in the
  /// order they should be written.
  ///
  /// A voice is one line wherever it goes, and is written in one pass even
  /// when it moves between the staves: torn apart by staff, the slurs it
  /// carries across are read back with their ends in the wrong order. Only a
  /// voice number that sounds on two staves at once, as in a part that numbers
  /// the voices of each staff from one, is written a staff at a time.
  List<_VoiceGroup> _voiceGroups(model.Measure measure) {
    final ordered = measure.eventsInOrder;

    final soundingOnTwoStaves = <int>{};
    final reached = <int, Map<int, model.Fraction>>{};
    for (final event in ordered) {
      if (!event.duration.isPositive) continue;
      final ends = reached.putIfAbsent(event.voice, () => {});
      for (final MapEntry(key: staff, value: end) in ends.entries) {
        if (staff != event.staff && end > event.position) {
          soundingOnTwoStaves.add(event.voice);
        }
      }
      final end = ends[event.staff];
      if (end == null || event.endPosition > end) {
        ends[event.staff] = event.endPosition;
      }
    }

    final lines = <(int?, int), List<model.MusicalEvent>>{};
    for (final event in measure.events) {
      final key = soundingOnTwoStaves.contains(event.voice)
          ? (event.staff, event.voice)
          : (null, event.voice);
      lines.putIfAbsent(key, () => []).add(event);
    }

    final result = <_VoiceGroup>[];
    for (final events in lines.values) {
      // Within a line, what takes no time comes before the note it stands
      // at, whichever staff either is on: a grace note of the left hand that
      // leads into a note of the right is written, and so read, ahead of it.
      // Otherwise the order is the measure's own.
      final inOrder = events.indexed.toList()
        ..sort((a, b) {
          final (aListed, aEvent) = a;
          final (bListed, bEvent) = b;
          final byTime = aEvent.position.compareTo(bEvent.position);
          if (byTime != 0) return byTime;
          final aWaits = aEvent.duration.isPositive;
          final bWaits = bEvent.duration.isPositive;
          if (aWaits != bWaits) return aWaits ? 1 : -1;
          return aListed.compareTo(bListed);
        });
      final (_, first) = inOrder.first;
      result.add(
        _VoiceGroup(first.staff, first.voice)
          ..events.addAll([for (final (_, event) in inOrder) event]),
      );
    }
    result.sort((a, b) {
      final byStaff = a.staff.compareTo(b.staff);
      return byStaff != 0 ? byStaff : a.voice.compareTo(b.voice);
    });
    return result;
  }

  // ------------------------------------------------------------- attributes

  dom.Attributes _writeAttributes(
    model.MeasureAttributes attributes, {
    required bool includeDivisions,
  }) => dom.Attributes(
    divisions: includeDivisions ? divisions.toDouble() : null,
    key: [
      for (final entry in attributes.keys.entries)
        dom.Key(
          number: entry.key == model.allStaves ? null : entry.key,
          items: [
            dom.KeyItem(fifths: entry.value.fifths),
            // "none" as well: a key without a stated mode is read as major.
            dom.KeyItem(mode: entry.value.mode.name),
          ],
        ),
    ],
    time: [
      if (attributes.time != null)
        _writeTime(attributes.time!, printed: attributes.printTime),
    ],
    staves: attributes.staves,
    instruments: attributes.instruments,
    clef: [
      for (final entry in attributes.clefs.entries)
        dom.Clef(
          sign: _clefSign(entry.value.sign),
          line: entry.value.line,
          clefOctaveChange: entry.value.octaveChange == 0
              ? null
              : entry.value.octaveChange,
          number: entry.key == model.allStaves ? null : entry.key,
        ),
    ],
    transpose: [
      for (final entry in attributes.transposes.entries)
        dom.Transpose(
          // The octaves are those of the letter names, and the semitones
          // are what is left once they are taken off: not the semitones
          // within an octave, which are another count where the file gave
          // no letter names and seven semitones down is no step at all.
          diatonic: entry.value.interval.diatonicSteps % 7,
          chromatic:
              (entry.value.interval.chromaticSemitones -
                      12 * (entry.value.interval.diatonicSteps / 7).floor())
                  .toDouble(),
          octaveChange: (entry.value.interval.diatonicSteps / 7).floor(),
          doubleValue: entry.value.doubled ? dom.Double() : null,
          number: entry.key == model.allStaves ? null : entry.key,
        ),
    ],
    staffDetails: [
      for (final entry in attributes.staffDetails.entries)
        dom.StaffDetails(
          number: entry.key == model.allStaves ? null : entry.key,
          staffType: dom.StaffType.parse(entry.value.staffType),
          staffLines: entry.value.staffLines,
          staffTuning: [
            for (final tuning in entry.value.tunings)
              if (dom.Step.parse(tuning.step) case final step?)
                dom.StaffTuning(
                  line: tuning.line,
                  tuningStep: step,
                  tuningAlter: tuning.alter == 0 ? null : tuning.alter,
                  tuningOctave: tuning.octave,
                ),
          ],
          capo: entry.value.capo,
          staffSize: entry.value.staffSize == null
              ? null
              : dom.StaffSize(value: entry.value.staffSize!),
          showFrets: dom.ShowFrets.parse(entry.value.showFrets),
          printObject: entry.value.printObject ? null : dom.YesNo.no,
          printSpacing: entry.value.printSpacing ? null : dom.YesNo.no,
        ),
    ],
    // Only the multi-measure rest: it is the one measure style the model
    // interprets, and so the one it can be trusted to hand back unchanged.
    measureStyle: [
      for (final style in attributes.measureStyles)
        if (style.multipleRest != null)
          dom.MeasureStyle(
            number: style.staffNumber,
            multipleRest: dom.MultipleRest(
              value: style.multipleRest!,
              useSymbols: style.multipleRestUseSymbols ? dom.YesNo.yes : null,
            ),
          ),
    ],
  );

  dom.Time _writeTime(model.TimeSignature time, {required bool printed}) =>
      dom.Time(
        printObject: printed ? null : dom.YesNo.no,
        symbol: switch (time.symbol) {
          model.TimeSymbol.common => dom.TimeSymbol.common,
          model.TimeSymbol.cut => dom.TimeSymbol.cut,
          model.TimeSymbol.singleNumber => dom.TimeSymbol.singleNumber,
          model.TimeSymbol.note => dom.TimeSymbol.note,
          model.TimeSymbol.dottedNote => dom.TimeSymbol.dottedNote,
          model.TimeSymbol.normal || model.TimeSymbol.none => null,
        },
        items: [
          for (final component in time.components) ...[
            dom.TimeItem(beats: component.beats.join('+')),
            dom.TimeItem(beatType: '${component.beatType}'),
          ],
        ],
      );

  /// Writes [barline] at [location], which is the side of the measure it is
  /// kept on: a barline put in a measure's left slot is a left barline
  /// whatever its own location was left saying.
  dom.Barline _writeBarline(
    model.Barline barline, {
    required dom.RightLeftMiddle location,
  }) => dom.Barline(
    location: location,
    barStyle: dom.BarStyleColor(value: _barStyle(barline.style)),
    repeat: barline.repeat == null
        ? null
        : dom.Repeat(
            direction:
                barline.repeat!.direction == model.RepeatDirection.forward
                ? dom.BackwardForward.forward
                : dom.BackwardForward.backward,
            times: barline.repeat!.times,
            winged: dom.Winged.parse(barline.repeat!.winged),
          ),
    fermata: [for (final fermata in barline.fermatas) _fermata(fermata)],
    ending: barline.ending == null
        ? null
        : dom.Ending(
            value: barline.ending!.text ?? '',
            number: barline.ending!.numbers.join(', '),
            type: switch (barline.ending!.type) {
              model.EndingType.start => dom.StartStopDiscontinue.start,
              model.EndingType.stop => dom.StartStopDiscontinue.stop,
              model.EndingType.discontinue =>
                dom.StartStopDiscontinue.discontinue,
            },
          ),
    segno: barline.segno ? dom.Segno() : null,
    coda: barline.coda ? dom.Coda() : null,
  );

  // ------------------------------------------------------------------ notes

  List<dom.MusicDataItem> _writeChord(model.Chord chord) {
    final notes = <dom.MusicDataItem>[];
    final ordered = chord.sortedNotes;
    for (var index = 0; index < ordered.length; index++) {
      notes.add(
        dom.MusicDataItem(
          note: _writeNote(
            chord,
            ordered[index],
            isChordMember: index > 0,
            // Notations belong on the first note of a chord only.
            includeNotations: index == 0,
          ),
        ),
      );
    }
    return notes;
  }

  dom.Note _writeNote(
    model.Chord chord,
    model.Note note, {
    required bool isChordMember,
    required bool includeNotations,
  }) {
    final items = <dom.NoteItem>[];
    final grace = chord.grace;
    if (grace != null) {
      items.add(
        dom.NoteItem(
          grace: dom.Grace(
            slash: grace.slash ? dom.YesNo.yes : null,
            stealTimePrevious: grace.stealTimePrevious,
            stealTimeFollowing: grace.stealTimeFollowing,
            makeTime: grace.makeTime,
          ),
        ),
      );
    }
    if (chord.cue) items.add(dom.NoteItem(cue: dom.Empty()));
    if (isChordMember) items.add(dom.NoteItem(chord: dom.Empty()));

    final pitch = note.pitch;
    if (pitch != null) {
      items.add(
        dom.NoteItem(
          pitch: dom.Pitch(
            step: _step(pitch.step),
            alter: pitch.alter == 0 ? null : pitch.alter,
            octave: pitch.octave,
          ),
        ),
      );
    } else {
      final display = note.unpitchedPosition;
      items.add(
        dom.NoteItem(
          unpitched: dom.Unpitched(
            displayStep: display == null ? null : _step(display.step),
            displayOctave: display?.octave,
          ),
        ),
      );
    }

    if (!chord.isGrace) {
      items.add(dom.NoteItem(duration: _divisions(chord.rhythm.value)));
    }
    for (final tie in _tieTypes(note.tie)) {
      items.add(dom.NoteItem(tie: dom.Tie(type: tie)));
    }
    if (note.instrumentId != null) {
      items.add(
        dom.NoteItem(instrument: dom.Instrument(id: note.instrumentId!)),
      );
    }
    items.add(dom.NoteItem(voice: '${chord.voice}'));
    items.add(
      dom.NoteItem(
        type: dom.NoteType(
          value: _noteTypeValue(chord.rhythm.type),
          size: switch (chord.size) {
            model.NoteSize.full => null,
            model.NoteSize.cue => dom.SymbolSize.cue,
            model.NoteSize.graceCue => dom.SymbolSize.graceCue,
            model.NoteSize.large => dom.SymbolSize.large,
          },
        ),
      ),
    );
    for (var i = 0; i < chord.rhythm.dots; i++) {
      items.add(dom.NoteItem(dot: dom.EmptyPlacement()));
    }
    final accidental = note.accidental;
    if (accidental != null) {
      final value = dom.AccidentalValue.parse(accidental.type.xmlName);
      if (value != null) {
        items.add(
          dom.NoteItem(
            accidental: dom.Accidental(
              value: value,
              cautionary: accidental.cautionary ? dom.YesNo.yes : null,
              editorial: accidental.editorial ? dom.YesNo.yes : null,
              parentheses: accidental.parentheses ? dom.YesNo.yes : null,
              bracket: accidental.bracket ? dom.YesNo.yes : null,
            ),
          ),
        );
      }
    }
    if (chord.rhythm.isTuplet) {
      items.add(
        dom.NoteItem(
          timeModification: dom.TimeModification(
            actualNotes: chord.rhythm.timeModification.actualNotes,
            normalNotes: chord.rhythm.timeModification.normalNotes,
          ),
        ),
      );
    }
    if (!chord.printStem) {
      items.add(dom.NoteItem(stem: dom.Stem(value: dom.StemValue.none)));
    } else if (chord.stem != model.StemDirection.none) {
      items.add(dom.NoteItem(stem: dom.Stem(value: _stemValue(chord.stem))));
    }
    // Parentheses are an attribute of the notehead element, so a note in
    // parentheses needs one even when its shape is the ordinary one.
    final notehead =
        note.notehead ?? (note.parentheses ? model.NoteheadShape.normal : null);
    if (notehead != null) {
      final value = dom.NoteheadValue.parse(notehead.xmlName);
      if (value != null) {
        items.add(
          dom.NoteItem(
            notehead: dom.Notehead(
              value: value,
              filled: switch (note.filledNotehead) {
                true => dom.YesNo.yes,
                false => dom.YesNo.no,
                null => null,
              },
              parentheses: note.parentheses ? dom.YesNo.yes : null,
            ),
          ),
        );
      }
    }
    items.add(dom.NoteItem(staff: chord.staff));
    for (final beam in chord.beams) {
      items.add(
        dom.NoteItem(
          beam: dom.Beam(value: _beamValue(beam.state), number: beam.level),
        ),
      );
    }

    if (includeNotations) {
      final notations = _writeNotations(chord, note);
      if (notations != null) items.add(dom.NoteItem(notations: notations));
      for (final lyric in chord.lyrics) {
        items.add(dom.NoteItem(lyric: _writeLyric(lyric)));
      }
    } else {
      final own = _writeOwnNotations(chord, note);
      if (own != null) items.add(dom.NoteItem(notations: own));
    }

    return dom.Note(
      items: items,
      color: note.color,
      printObject: note.printObject ? null : dom.YesNo.no,
      printSpacing: note.printSpacing ? null : dom.YesNo.no,
    );
  }

  dom.Note _writeRest(model.Rest rest) {
    final display = rest.displayPitch;
    final notations = [
      ..._writeTuplets(rest),
      for (final fermata in rest.fermatas)
        dom.NotationsItem(fermata: _fermata(fermata)),
    ];
    return dom.Note(
      items: [
        if (rest.cue) dom.NoteItem(cue: dom.Empty()),
        dom.NoteItem(
          rest: dom.Rest(
            measure: rest.isMeasureRest ? dom.YesNo.yes : null,
            displayStep: display == null ? null : _step(display.step),
            displayOctave: display?.octave,
          ),
        ),
        dom.NoteItem(duration: _divisions(rest.duration)),
        dom.NoteItem(voice: '${rest.voice}'),
        if (!rest.isMeasureRest) ...[
          dom.NoteItem(
            type: dom.NoteType(value: _noteTypeValue(rest.rhythm.type)),
          ),
          for (var i = 0; i < rest.rhythm.dots; i++)
            dom.NoteItem(dot: dom.EmptyPlacement()),
          // A rest inside a tuplet is shortened by it as the notes are, and
          // a reader that is not told so takes the rest at its plain length
          // and moves everything after it along.
          if (rest.rhythm.isTuplet)
            dom.NoteItem(
              timeModification: dom.TimeModification(
                actualNotes: rest.rhythm.timeModification.actualNotes,
                normalNotes: rest.rhythm.timeModification.normalNotes,
              ),
            ),
        ],
        dom.NoteItem(staff: rest.staff),
        if (notations.isNotEmpty)
          dom.NoteItem(notations: dom.Notations(items: notations)),
      ],
      printObject: rest.printObject ? null : dom.YesNo.no,
      printSpacing: rest.printSpacing ? null : dom.YesNo.no,
    );
  }

  /// The number [slur] is written with, at the end of it that is being
  /// written.
  ///
  /// Its own, unless a slur that is half written has that number: a file
  /// tells two slurs that are open at once apart by their numbers and by
  /// nothing else, and the slurs of a score built in code are all number 1
  /// unless they were told otherwise. It then takes the lowest number that
  /// is free, of the sixteen a file has.
  int _writtenNumberOf(model.Slur slur) {
    final halfWritten = _numbersOfHalfWrittenSlurs.remove(slur);
    if (halfWritten != null) return halfWritten;

    final taken = _numbersOfHalfWrittenSlurs.values.toSet();
    var number = slur.number;
    if (taken.contains(number)) {
      for (var free = 1; free <= 16; free++) {
        if (taken.contains(free)) continue;
        number = free;
        break;
      }
    }
    // One that begins and ends on the same chord is written whole at once.
    if (!identical(slur.start, slur.end)) {
      _numbersOfHalfWrittenSlurs[slur] = number;
    }
    return number;
  }

  /// The `<notations>` of the first note of a chord, which carries what is
  /// said of the chord as a whole along with what is its own.
  dom.Notations? _writeNotations(model.Chord chord, model.Note note) {
    final items = <dom.NotationsItem>[..._writeTied(chord, note)];

    // The slurs that end here before the ones that begin here. Two slurs
    // that meet on a note commonly carry the same number, and a reader that
    // is given the beginning first takes the ending after it for the end of
    // the new slur: one slur from this note to itself, and no other.
    for (final spanner in _endsAt[chord] ?? const <model.Spanner>[]) {
      if (spanner is model.Slur) {
        items.add(
          dom.NotationsItem(
            slur: dom.Slur(
              type: dom.StartStopContinue.stop,
              number: _writtenNumberOf(spanner),
            ),
          ),
        );
      }
    }
    for (final spanner in _startsAt[chord] ?? const <model.Spanner>[]) {
      if (spanner is model.Slur) {
        items.add(
          dom.NotationsItem(
            // The side the slur is bowed to goes on the note it starts from,
            // which is where a reader looks for it.
            slur: dom.Slur(
              type: dom.StartStopContinue.start,
              number: _writtenNumberOf(spanner),
              placement: switch (spanner.placement) {
                model.Placement.above => dom.AboveBelow.above,
                model.Placement.below => dom.AboveBelow.below,
                null => null,
              },
              orientation: switch (spanner.orientation) {
                model.LineOrientation.over => dom.OverUnder.over,
                model.LineOrientation.under => dom.OverUnder.under,
                model.LineOrientation.auto => null,
              },
              lineType: _lineType(spanner.lineStyle),
            ),
          ),
        );
      }
    }
    items.addAll(_writeTuplets(chord));

    final technical = _writeTechnical(chord, note, isFirstOfChord: true);
    if (technical != null) {
      items.add(dom.NotationsItem(technical: technical));
    }

    if (chord.articulations.isNotEmpty) {
      items.add(
        dom.NotationsItem(
          articulations: dom.Articulations(
            items: [
              for (final articulation in chord.articulations)
                _articulationItem(articulation),
            ],
          ),
        ),
      );
    }
    if (chord.ornaments.isNotEmpty || chord.tremolo != null) {
      final tremolo = chord.tremolo;
      items.add(
        dom.NotationsItem(
          ornaments: dom.Ornaments(
            items: [
              for (final ornament in chord.ornaments) _ornamentItem(ornament),
              if (tremolo != null)
                dom.OrnamentsItem(
                  tremolo: dom.Tremolo(
                    value: tremolo.marks,
                    type: switch (tremolo.kind) {
                      model.TremoloKind.start => dom.TremoloType.start,
                      model.TremoloKind.stop => dom.TremoloType.stop,
                      model.TremoloKind.unmeasured =>
                        dom.TremoloType.unmeasured,
                      model.TremoloKind.single => dom.TremoloType.single,
                    },
                  ),
                ),
            ],
          ),
        ),
      );
    }
    for (final fermata in chord.fermatas) {
      items.add(dom.NotationsItem(fermata: _fermata(fermata)));
    }
    if (chord.arpeggiate) {
      items.add(dom.NotationsItem(arpeggiate: dom.Arpeggiate()));
    }
    if (chord.nonArpeggiate) {
      items.add(
        dom.NotationsItem(
          nonArpeggiate: dom.NonArpeggiate(type: dom.TopBottom.bottom),
        ),
      );
    }

    return items.isEmpty ? null : dom.Notations(items: items);
  }

  /// The `<notations>` of a chord note other than the first, which carries
  /// only what is its own: its tie, how it is fingered, and its place in an
  /// arpeggio, which the format marks on every note the sign reaches.
  dom.Notations? _writeOwnNotations(model.Chord chord, model.Note note) {
    final technical = _writeTechnical(chord, note, isFirstOfChord: false);
    final items = [
      ..._writeTied(chord, note),
      if (technical != null) dom.NotationsItem(technical: technical),
      if (chord.arpeggiate) dom.NotationsItem(arpeggiate: dom.Arpeggiate()),
      // The bracket of a chord that is not to be spread is closed on its
      // highest note, which is the last one written.
      if (chord.nonArpeggiate && identical(note, chord.sortedNotes.last))
        dom.NotationsItem(
          nonArpeggiate: dom.NonArpeggiate(type: dom.TopBottom.top),
        ),
    ];
    return items.isEmpty ? null : dom.Notations(items: items);
  }

  /// The `<tied>` elements of [note]: one for a tie it ends, one for a tie it
  /// begins.
  ///
  /// The side a tie is bowed to and the line it is drawn in are written on
  /// the element that starts it, which is where a reader looks for them. A
  /// note that ends one tie and begins the next has an element for each, and
  /// the one that ends a tie says nothing about the tie that follows.
  List<dom.NotationsItem> _writeTied(model.Chord chord, model.Note note) {
    if (!note.tied) return const [];
    final tie = _startsAt[chord]
        ?.whereType<model.Tie>()
        .where((tie) => identical(chord.notes[tie.startNoteIndex], note))
        .firstOrNull;
    return [
      for (final type in _tiedTypes(note.tie))
        dom.NotationsItem(
          tied: type == dom.TiedType.start
              ? dom.Tied(
                  type: type,
                  orientation: switch (tie?.orientation) {
                    model.LineOrientation.over => dom.OverUnder.over,
                    model.LineOrientation.under => dom.OverUnder.under,
                    model.LineOrientation.auto || null => null,
                  },
                  placement: switch (tie?.placement) {
                    model.Placement.above => dom.AboveBelow.above,
                    model.Placement.below => dom.AboveBelow.below,
                    null => null,
                  },
                  lineType: _lineType(tie?.lineStyle),
                )
              : dom.Tied(type: type),
        ),
    ];
  }

  /// The `<tuplet>` elements of the tuplets that end and that begin on
  /// [event], a rest as readily as a chord.
  ///
  /// The endings first, as with slurs. What a tuplet looks like is said where
  /// it begins, and only where it differs from what a reader assumes of one
  /// that says nothing: a number, printed above.
  List<dom.NotationsItem> _writeTuplets(model.MusicalEvent event) {
    final ratio = switch (event) {
      model.Chord(:final rhythm) ||
      model.Rest(:final rhythm) => rhythm.timeModification,
      _ => model.TimeModification.none,
    };
    return [
      for (final spanner in _endsAt[event] ?? const <model.Spanner>[])
        if (spanner is model.Tuplet)
          dom.NotationsItem(
            tuplet: dom.Tuplet(
              type: dom.StartStop.stop,
              number: spanner.number,
            ),
          ),
      for (final spanner in _startsAt[event] ?? const <model.Spanner>[])
        if (spanner is model.Tuplet)
          dom.NotationsItem(
            tuplet: dom.Tuplet(
              type: dom.StartStop.start,
              number: spanner.number,
              bracket: switch (spanner.bracket) {
                true => dom.YesNo.yes,
                false => dom.YesNo.no,
                null => null,
              },
              showNumber: spanner.showNumber ? null : dom.ShowTuplet.none,
              placement: spanner.placement == model.Placement.below
                  ? dom.AboveBelow.below
                  : null,
              // The figures, where they are not those of the notes under the
              // bracket: the inner bracket of a triplet inside a triplet
              // reads 3 over notes that are each a ninth.
              tupletActual: spanner.actualNotes == ratio.actualNotes
                  ? null
                  : dom.TupletPortion(
                      tupletNumber: dom.TupletNumber(
                        value: spanner.actualNotes,
                      ),
                    ),
              tupletNormal: spanner.normalNotes == ratio.normalNotes
                  ? null
                  : dom.TupletPortion(
                      tupletNumber: dom.TupletNumber(
                        value: spanner.normalNotes,
                      ),
                    ),
            ),
          ),
    ];
  }

  /// How one note is played: the string and fret a tablature staff is written
  /// from, the fingers, whether it is a harmonic, how its string is bent, and
  /// the hammer-ons and pull-offs that end and begin on it. On the first note
  /// of a chord, also what the chord as a whole is told to do: the bow, the
  /// tongue, the mute.
  dom.Technical? _writeTechnical(
    model.Chord chord,
    model.Note note, {
    required bool isFirstOfChord,
  }) {
    final hole = note.hole;
    final arrow = note.arrow;
    final handbell = note.handbell;
    final harmonMute = note.harmonMute;
    final tap = note.tap;
    final otherTechnical = note.otherTechnical;
    final items = [
      if (note.harmonic != null)
        dom.TechnicalItem(
          harmonic: dom.Harmonic(
            natural: note.harmonic == model.Harmonic.natural
                ? dom.Empty()
                : null,
            artificial: note.harmonic == model.Harmonic.artificial
                ? dom.Empty()
                : null,
          ),
        ),
      if (note.fingering != null)
        dom.TechnicalItem(fingering: dom.Fingering(value: note.fingering!)),
      if (note.pluck != null)
        dom.TechnicalItem(pluck: dom.PlacementText(value: note.pluck!)),
      if (note.string != null)
        dom.TechnicalItem(string: dom.StringElement(value: note.string!)),
      if (note.fret != null)
        dom.TechnicalItem(fret: dom.Fret(value: note.fret!)),
      ..._writeHammerOnsAndPullOffs(chord, note),
      for (final bend in note.bends)
        dom.TechnicalItem(
          bend: dom.Bend(
            bendAlter: bend.semitones,
            preBend: bend.preBend ? dom.Empty() : null,
            release: bend.release ? dom.Release() : null,
            withBar: switch (bend.withBar) {
              final words? => dom.PlacementText(value: words),
              null => null,
            },
            shape: switch (bend.shape) {
              model.BendShape.angled => dom.BendShape.angled,
              model.BendShape.curved => dom.BendShape.curved,
              null => null,
            },
          ),
        ),
      if (hole != null)
        dom.TechnicalItem(
          hole: dom.Hole(
            holeType: hole.type,
            holeClosed: dom.HoleClosed(
              value: switch (hole.openness) {
                model.Openness.closed => dom.HoleClosedValue.yes,
                model.Openness.open => dom.HoleClosedValue.no,
                model.Openness.half => dom.HoleClosedValue.half,
              },
              location: switch (hole.closedHalf) {
                model.ClosedHalf.right => dom.HoleClosedLocation.right,
                model.ClosedHalf.bottom => dom.HoleClosedLocation.bottom,
                model.ClosedHalf.left => dom.HoleClosedLocation.left,
                model.ClosedHalf.top => dom.HoleClosedLocation.top,
                null => null,
              },
            ),
            holeShape: hole.shape,
          ),
        ),
      if (arrow != null) dom.TechnicalItem(arrow: _arrow(arrow)),
      if (handbell != null)
        dom.TechnicalItem(
          handbell: dom.Handbell(value: _handbellValue(handbell)),
        ),
      if (harmonMute != null)
        dom.TechnicalItem(
          harmonMute: dom.HarmonMute(
            harmonClosed: dom.HarmonClosed(
              value: switch (harmonMute.openness) {
                model.Openness.closed => dom.HarmonClosedValue.yes,
                model.Openness.open => dom.HarmonClosedValue.no,
                model.Openness.half => dom.HarmonClosedValue.half,
              },
              location: switch (harmonMute.closedHalf) {
                model.ClosedHalf.right => dom.HarmonClosedLocation.right,
                model.ClosedHalf.bottom => dom.HarmonClosedLocation.bottom,
                model.ClosedHalf.left => dom.HarmonClosedLocation.left,
                model.ClosedHalf.top => dom.HarmonClosedLocation.top,
                null => null,
              },
            ),
          ),
        ),
      if (tap != null)
        dom.TechnicalItem(
          tap: dom.Tap(
            value: tap.text,
            hand: switch (tap.hand) {
              model.Hand.left => dom.TapHand.left,
              model.Hand.right => dom.TapHand.right,
              null => null,
            },
          ),
        ),
      if (otherTechnical != null)
        dom.TechnicalItem(
          otherTechnical: dom.OtherPlacementText(
            value: otherTechnical.text,
            smufl: otherTechnical.smuflGlyph,
          ),
        ),
      if (isFirstOfChord)
        for (final technical in chord.technicals)
          // A tap and a technique without a name are written by the notes
          // they are on, where a note says what is printed for them. A chord
          // that only names them, as one built in code may, has them written
          // here without it.
          if (!(technical == model.Technical.tap &&
                  chord.notes.any((note) => note.tap != null)) &&
              !(technical == model.Technical.otherTechnical &&
                  chord.notes.any((note) => note.otherTechnical != null)))
            ?_technicalItem(technical),
    ];
    return items.isEmpty ? null : dom.Technical(items: items);
  }

  /// The `<hammer-on>` and `<pull-off>` elements of the ones that end and
  /// that begin on [note].
  ///
  /// The endings first, as with slurs: a note in the middle of a run ends
  /// one and begins the next.
  List<dom.TechnicalItem> _writeHammerOnsAndPullOffs(
    model.Chord chord,
    model.Note note,
  ) {
    final items = <dom.TechnicalItem>[];
    for (final spanner in _endsAt[chord] ?? const <model.Spanner>[]) {
      if (spanner
          case model.HammerOn(:final endNoteIndex) ||
              model.PullOff(:final endNoteIndex)
          when identical(chord.notes.elementAtOrNull(endNoteIndex), note)) {
        final element = dom.HammerOnPullOff(
          value: '',
          type: dom.StartStop.stop,
          number: spanner.number,
        );
        items.add(
          spanner is model.PullOff
              ? dom.TechnicalItem(pullOff: element)
              : dom.TechnicalItem(hammerOn: element),
        );
      }
    }
    for (final spanner in _startsAt[chord] ?? const <model.Spanner>[]) {
      if (spanner
          case model.HammerOn(
                :final startNoteIndex,
                :final text,
                :final placement,
              ) ||
              model.PullOff(
                :final startNoteIndex,
                :final text,
                :final placement,
              )
          when identical(chord.notes.elementAtOrNull(startNoteIndex), note)) {
        final element = dom.HammerOnPullOff(
          // What is written over it, or nothing where that is left to
          // whoever draws it.
          value: text ?? '',
          type: dom.StartStop.start,
          number: spanner.number,
          placement: switch (placement) {
            model.Placement.above => dom.AboveBelow.above,
            model.Placement.below => dom.AboveBelow.below,
            null => null,
          },
        );
        items.add(
          spanner is model.PullOff
              ? dom.TechnicalItem(pullOff: element)
              : dom.TechnicalItem(hammerOn: element),
        );
      }
    }
    return items;
  }

  dom.Lyric _writeLyric(model.Lyric lyric) => dom.Lyric(
    number: '${lyric.number}',
    name: lyric.name,
    placement: lyric.placement == model.Placement.above
        ? dom.AboveBelow.above
        : dom.AboveBelow.below,
    items: [
      dom.LyricItem(syllabic: _syllabicValue(lyric.syllabic)),
      dom.LyricItem(text: dom.TextElementData(value: lyric.text)),
      // The syllables that share the note, each after the sign that joins
      // it to the one before. That sign is kept by the syllable it follows,
      // and is written empty where the choice of it is left open.
      for (final (index, syllable) in lyric.joinedSyllables.indexed) ...[
        dom.LyricItem(
          elision: dom.Elision(
            value:
                (index == 0
                    ? lyric.elision
                    : lyric.joinedSyllables[index - 1].elision) ??
                '',
          ),
        ),
        dom.LyricItem(syllabic: _syllabicValue(syllable.syllabic)),
        dom.LyricItem(text: dom.TextElementData(value: syllable.text)),
      ],
      if (lyric.extend) dom.LyricItem(extend: dom.Extend()),
    ],
  );

  // ---------------------------------------------------------------- harmony

  dom.Harmony _writeHarmony(
    model.Harmony harmony, {
    required dom.Offset? offset,
  }) => dom.Harmony(
    items: [
      dom.HarmonyItem(
        root: dom.Root(
          rootStep: dom.RootStep(value: _step(harmony.root.step)),
          rootAlter: harmony.root.alter == 0
              ? null
              : dom.HarmonyAlter(value: harmony.root.alter),
        ),
      ),
      dom.HarmonyItem(
        kind: dom.Kind(
          value:
              dom.KindValue.parse(harmony.kind.xmlName) ?? dom.KindValue.other,
          // Only when the file's own wording is being kept; a kind that reads
          // the same either way is left for the reader to spell.
          text: harmony.text,
        ),
      ),
      if (harmony.bass != null)
        dom.HarmonyItem(
          bass: dom.Bass(
            bassStep: dom.BassStep(value: _step(harmony.bass!.step)),
            bassAlter: harmony.bass!.alter == 0
                ? null
                : dom.HarmonyAlter(value: harmony.bass!.alter),
          ),
        ),
      if (offset != null) dom.HarmonyItem(offset: offset),
      dom.HarmonyItem(staff: harmony.staff),
    ],
  );

  // ------------------------------------------------------------- directions

  /// Writes [direction], or nothing where there is nothing of it to write.
  ///
  /// A `<direction>` has to say at least one thing, and what the model has
  /// no name for it cannot say again. Of a direction made up only of such
  /// things, the playback it carried is still written, as the `<sound>` a
  /// file puts between the notes; without that there is nothing left.
  dom.MusicDataItem? _writeDirection(
    model.Direction direction, {
    required dom.Offset? offset,
  }) {
    final types = [
      for (final type in direction.types)
        if (_writeDirectionType(type) case final item?)
          dom.DirectionType(items: [item]),
    ];
    final sound = direction.sound == null
        ? null
        : _writeSound(direction.sound!);
    if (types.isEmpty) {
      if (sound == null) return null;
      if (offset != null) sound.items.add(dom.SoundItem(offset: offset));
      return dom.MusicDataItem(sound: sound);
    }
    return dom.MusicDataItem(
      direction: dom.Direction(
        offset: offset,
        placement: direction.placement == model.Placement.above
            ? dom.AboveBelow.above
            : dom.AboveBelow.below,
        voice: '${direction.voice}',
        staff: direction.staff,
        directionType: types,
        sound: sound,
      ),
    );
  }

  dom.DirectionTypeItem? _writeDirectionType(model.DirectionType type) {
    switch (type) {
      case final model.DynamicsDirection dynamics:
        return dom.DirectionTypeItem(
          dynamics: dom.Dynamics(
            items: [
              for (final mark in dynamics.marks) _dynamicsItem(mark),
              if (dynamics.otherText != null)
                dom.DynamicsItem(
                  otherDynamics: dom.OtherText(value: dynamics.otherText!),
                ),
            ],
          ),
        );
      case final model.WordsDirection words:
        return dom.DirectionTypeItem(
          words: dom.FormattedTextId(
            value: words.text,
            fontStyle: dom.FontStyle.parse(words.fontStyle),
            fontWeight: dom.FontWeight.parse(words.fontWeight),
            fontSize: _number(words.fontSize),
          ),
        );
      case final model.WedgeDirection wedge:
        return dom.DirectionTypeItem(
          wedge: dom.Wedge(
            type: switch (wedge.type) {
              model.WedgeType.crescendo => dom.WedgeType.crescendo,
              model.WedgeType.diminuendo => dom.WedgeType.diminuendo,
              model.WedgeType.stop => dom.WedgeType.stop,
              model.WedgeType.wedgeContinue => dom.WedgeType.continueValue,
            },
            number: wedge.number,
            spread: wedge.spread,
          ),
        );
      case final model.MetronomeDirection metronome:
        final secondBeatUnit = metronome.secondBeatUnit;
        // A mark has to say what its note is equal to, or it is not one a
        // program that checks the file will take: where the score says
        // neither a number, nor words in place of one, nor a second note,
        // it is written equal to nothing.
        final perMinute =
            _number(metronome.perMinute) ??
            metronome.perMinuteText ??
            (secondBeatUnit == null ? '' : null);
        return dom.DirectionTypeItem(
          metronome: dom.Metronome(
            parentheses: metronome.parentheses ? dom.YesNo.yes : null,
            items: [
              dom.MetronomeItem(beatUnit: _noteTypeValue(metronome.beatUnit)),
              for (var i = 0; i < metronome.beatUnitDots; i++)
                dom.MetronomeItem(beatUnitDot: dom.Empty()),
              if (perMinute != null)
                dom.MetronomeItem(
                  perMinute: dom.PerMinute(value: perMinute),
                ),
              if (secondBeatUnit != null) ...[
                dom.MetronomeItem(beatUnit: _noteTypeValue(secondBeatUnit)),
                for (var i = 0; i < metronome.secondBeatUnitDots; i++)
                  dom.MetronomeItem(beatUnitDot: dom.Empty()),
              ],
            ],
          ),
        );
      case final model.OctaveShiftDirection shift:
        return dom.DirectionTypeItem(
          octaveShift: dom.OctaveShift(
            type: switch (shift.type) {
              model.OctaveShiftType.up => dom.UpDownStopContinue.up,
              model.OctaveShiftType.down => dom.UpDownStopContinue.down,
              model.OctaveShiftType.stop => dom.UpDownStopContinue.stop,
              model.OctaveShiftType.octaveContinue =>
                dom.UpDownStopContinue.continueValue,
            },
            size: shift.size,
            number: shift.number,
          ),
        );
      case final model.PedalDirection pedal:
        return dom.DirectionTypeItem(
          pedal: dom.Pedal(
            type: switch (pedal.type) {
              model.PedalType.start => dom.PedalType.start,
              model.PedalType.stop => dom.PedalType.stop,
              model.PedalType.sostenuto => dom.PedalType.sostenuto,
              model.PedalType.change => dom.PedalType.change,
              model.PedalType.pedalContinue => dom.PedalType.continueValue,
              model.PedalType.discontinue => dom.PedalType.discontinue,
              model.PedalType.resume => dom.PedalType.resume,
            },
            line: pedal.line ? dom.YesNo.yes : null,
            // Said either way: left out, it is read as there beside no
            // line and as not there beside one.
            sign: pedal.sign ? dom.YesNo.yes : dom.YesNo.no,
          ),
        );
      case final model.RehearsalDirection rehearsal:
        return dom.DirectionTypeItem(
          rehearsal: dom.FormattedTextId(
            value: rehearsal.text,
            enclosure: dom.EnclosureShape.parse(rehearsal.enclosure),
          ),
        );
      case model.SegnoDirection():
        return dom.DirectionTypeItem(segno: dom.Segno());
      case model.CodaDirection():
        return dom.DirectionTypeItem(coda: dom.Coda());
      case final model.BracketDirection bracket:
        return dom.DirectionTypeItem(
          bracket: dom.Bracket(
            type: switch (bracket.type) {
              model.BracketType.start => dom.StartStopContinue.start,
              model.BracketType.stop => dom.StartStopContinue.stop,
              model.BracketType.bracketContinue =>
                dom.StartStopContinue.continueValue,
            },
            number: bracket.number,
            lineEnd: switch (bracket.lineEnd) {
              model.LineEnd.up => dom.LineEnd.up,
              model.LineEnd.down => dom.LineEnd.down,
              model.LineEnd.both => dom.LineEnd.both,
              model.LineEnd.arrow => dom.LineEnd.arrow,
              model.LineEnd.none => dom.LineEnd.none,
            },
            lineType: _lineType(bracket.lineStyle),
          ),
        );
      case model.UnknownDirection():
        return null;
    }
  }

  dom.Sound _writeSound(model.SoundInfo sound) => dom.Sound(
    tempo: sound.tempo,
    dynamics: sound.dynamics,
    dacapo: sound.dacapo ? dom.YesNo.yes : null,
    segno: sound.segno,
    dalsegno: sound.dalsegno,
    coda: sound.coda,
    tocoda: sound.tocoda,
    fine: sound.fine,
    forwardRepeat: sound.forwardRepeat ? dom.YesNo.yes : null,
    pizzicato: switch (sound.pizzicato) {
      true => dom.YesNo.yes,
      false => dom.YesNo.no,
      null => null,
    },
  );

  // ------------------------------------------------------------- conversion

  /// A length in whole notes as a count of divisions.
  double _divisions(model.Fraction value) =>
      (value * model.Fraction(divisions * 4)).toDouble();

  /// [value] as a file writes a number, or nothing where there is none to
  /// write: no file can say infinity.
  static String? _number(double? value) {
    if (value == null || !value.isFinite) return null;
    return value == value.roundToDouble() ? '${value.toInt()}' : '$value';
  }

  /// The `line-type` of a slur, a tie or a bracket; left unsaid for a solid
  /// one, which is what a reader assumes.
  static dom.LineType? _lineType(model.LineStyle? style) => switch (style) {
    model.LineStyle.dashed => dom.LineType.dashed,
    model.LineStyle.dotted => dom.LineType.dotted,
    model.LineStyle.solid || null => null,
  };

  /// The `<tied>` types drawn for a tie state. Separate from [_tieTypes]
  /// because `<tie>` records the sound and `<tied>` the drawn curve, and the
  /// two use different enumerations.
  static List<dom.TiedType> _tiedTypes(model.TieState tie) => switch (tie) {
    model.TieState.none => const [],
    model.TieState.start => const [dom.TiedType.start],
    model.TieState.stop => const [dom.TiedType.stop],
    model.TieState.stopStart => const [dom.TiedType.stop, dom.TiedType.start],
  };

  static List<dom.StartStop> _tieTypes(model.TieState tie) => switch (tie) {
    model.TieState.none => const [],
    model.TieState.start => const [dom.StartStop.start],
    model.TieState.stop => const [dom.StartStop.stop],
    model.TieState.stopStart => const [dom.StartStop.stop, dom.StartStop.start],
  };
}

class _VoiceGroup {
  _VoiceGroup(
    this.staff,
    this.voice,
  );

  /// The staff the line begins on, which is what the lines are ordered by.
  final int staff;
  final int voice;
  final List<model.MusicalEvent> events = [];
}

// ------------------------------------------------------------- enum mapping

dom.Step _step(model.Step step) => switch (step) {
  model.Step.a => dom.Step.a,
  model.Step.b => dom.Step.b,
  model.Step.c => dom.Step.c,
  model.Step.d => dom.Step.d,
  model.Step.e => dom.Step.e,
  model.Step.f => dom.Step.f,
  model.Step.g => dom.Step.g,
};

dom.ClefSign _clefSign(model.ClefSign sign) => switch (sign) {
  model.ClefSign.g => dom.ClefSign.g,
  model.ClefSign.f => dom.ClefSign.f,
  model.ClefSign.c => dom.ClefSign.c,
  model.ClefSign.percussion => dom.ClefSign.percussion,
  model.ClefSign.tab => dom.ClefSign.tAB,
  model.ClefSign.jianpu => dom.ClefSign.jianpu,
  model.ClefSign.none => dom.ClefSign.none,
};

dom.BarStyle _barStyle(model.BarStyle style) => switch (style) {
  model.BarStyle.regular => dom.BarStyle.regular,
  model.BarStyle.dotted => dom.BarStyle.dotted,
  model.BarStyle.dashed => dom.BarStyle.dashed,
  model.BarStyle.heavy => dom.BarStyle.heavy,
  model.BarStyle.lightLight => dom.BarStyle.lightLight,
  model.BarStyle.lightHeavy => dom.BarStyle.lightHeavy,
  model.BarStyle.heavyLight => dom.BarStyle.heavyLight,
  model.BarStyle.heavyHeavy => dom.BarStyle.heavyHeavy,
  model.BarStyle.tick => dom.BarStyle.tick,
  model.BarStyle.short => dom.BarStyle.short,
  model.BarStyle.none => dom.BarStyle.none,
};

dom.NoteTypeValue _noteTypeValue(model.NoteType type) =>
    dom.NoteTypeValue.parse(type.xmlName) ?? dom.NoteTypeValue.quarter;

dom.StemValue _stemValue(model.StemDirection stem) => switch (stem) {
  model.StemDirection.up => dom.StemValue.up,
  model.StemDirection.down => dom.StemValue.down,
  model.StemDirection.double => dom.StemValue.doubleValue,
  model.StemDirection.none => dom.StemValue.none,
};

dom.BeamValue _beamValue(model.BeamState state) => switch (state) {
  model.BeamState.begin => dom.BeamValue.begin,
  model.BeamState.end => dom.BeamValue.end,
  model.BeamState.forwardHook => dom.BeamValue.forwardHook,
  model.BeamState.backwardHook => dom.BeamValue.backwardHook,
  model.BeamState.continueBeam => dom.BeamValue.continueValue,
};

dom.FermataShape _fermataShape(model.FermataShape shape) => switch (shape) {
  model.FermataShape.normal => dom.FermataShape.normal,
  model.FermataShape.angled => dom.FermataShape.angled,
  model.FermataShape.square => dom.FermataShape.square,
  model.FermataShape.doubleAngled => dom.FermataShape.doubleAngled,
  model.FermataShape.doubleSquare => dom.FermataShape.doubleSquare,
  model.FermataShape.doubleDot => dom.FermataShape.doubleDot,
  model.FermataShape.halfCurve => dom.FermataShape.halfCurve,
  model.FermataShape.curlew => dom.FermataShape.curlew,
};

dom.Fermata _fermata(model.Fermata fermata) => dom.Fermata(
  value: _fermataShape(fermata.shape),
  type: fermata.placement == model.Placement.below
      ? dom.UprightInverted.inverted
      : dom.UprightInverted.upright,
);

dom.Syllabic _syllabicValue(model.Syllabic syllabic) => switch (syllabic) {
  model.Syllabic.single => dom.Syllabic.single,
  model.Syllabic.begin => dom.Syllabic.begin,
  model.Syllabic.end => dom.Syllabic.end,
  model.Syllabic.middle => dom.Syllabic.middle,
};

dom.Arrow _arrow(model.Arrow arrow) => dom.Arrow(
  arrowDirection: switch (arrow.direction) {
    model.ArrowDirection.left => dom.ArrowDirection.left,
    model.ArrowDirection.up => dom.ArrowDirection.up,
    model.ArrowDirection.right => dom.ArrowDirection.right,
    model.ArrowDirection.down => dom.ArrowDirection.down,
    model.ArrowDirection.northwest => dom.ArrowDirection.northwest,
    model.ArrowDirection.northeast => dom.ArrowDirection.northeast,
    model.ArrowDirection.southeast => dom.ArrowDirection.southeast,
    model.ArrowDirection.southwest => dom.ArrowDirection.southwest,
    model.ArrowDirection.leftRight => dom.ArrowDirection.leftRight,
    model.ArrowDirection.upDown => dom.ArrowDirection.upDown,
    model.ArrowDirection.northwestSoutheast =>
      dom.ArrowDirection.northwestSoutheast,
    model.ArrowDirection.northeastSouthwest =>
      dom.ArrowDirection.northeastSouthwest,
    model.ArrowDirection.other => dom.ArrowDirection.other,
    null => null,
  },
  arrowStyle: switch (arrow.style) {
    model.ArrowStyle.single => dom.ArrowStyle.single,
    model.ArrowStyle.double => dom.ArrowStyle.doubleValue,
    model.ArrowStyle.filled => dom.ArrowStyle.filled,
    model.ArrowStyle.hollow => dom.ArrowStyle.hollow,
    model.ArrowStyle.paired => dom.ArrowStyle.paired,
    model.ArrowStyle.combined => dom.ArrowStyle.combined,
    model.ArrowStyle.other => dom.ArrowStyle.other,
    null => null,
  },
  arrowhead: arrow.headOnly ? dom.Empty() : null,
  circularArrow: switch (arrow.rotation) {
    model.ArrowRotation.clockwise => dom.CircularArrow.clockwise,
    model.ArrowRotation.anticlockwise => dom.CircularArrow.anticlockwise,
    null => null,
  },
  smufl: arrow.smuflGlyph,
);

dom.HandbellValue _handbellValue(
  model.HandbellTechnique technique,
) => switch (technique) {
  model.HandbellTechnique.belltree => dom.HandbellValue.belltree,
  model.HandbellTechnique.damp => dom.HandbellValue.damp,
  model.HandbellTechnique.echo => dom.HandbellValue.echo,
  model.HandbellTechnique.gyro => dom.HandbellValue.gyro,
  model.HandbellTechnique.handMartellato => dom.HandbellValue.handMartellato,
  model.HandbellTechnique.malletLift => dom.HandbellValue.malletLift,
  model.HandbellTechnique.malletTable => dom.HandbellValue.malletTable,
  model.HandbellTechnique.martellato => dom.HandbellValue.martellato,
  model.HandbellTechnique.martellatoLift => dom.HandbellValue.martellatoLift,
  model.HandbellTechnique.mutedMartellato => dom.HandbellValue.mutedMartellato,
  model.HandbellTechnique.pluckLift => dom.HandbellValue.pluckLift,
  model.HandbellTechnique.swing => dom.HandbellValue.swing,
};

/// The element for what is said of a chord as a whole, or null for what is
/// written elsewhere: by the note it is on, with the finger, the string or
/// the value that comes with it, or as the two ends of a hammer-on.
dom.TechnicalItem? _technicalItem(model.Technical technical) =>
    switch (technical) {
      model.Technical.harmonic ||
      model.Technical.fingering ||
      model.Technical.pluck ||
      model.Technical.fret ||
      model.Technical.string => null,
      model.Technical.hammerOn ||
      model.Technical.pullOff ||
      model.Technical.bend ||
      model.Technical.hole ||
      model.Technical.arrow ||
      model.Technical.handbell ||
      model.Technical.harmonMute => null,
      model.Technical.upBow => dom.TechnicalItem(upBow: dom.EmptyPlacement()),
      model.Technical.downBow => dom.TechnicalItem(
        downBow: dom.EmptyPlacement(),
      ),
      model.Technical.openString => dom.TechnicalItem(
        openString: dom.EmptyPlacement(),
      ),
      model.Technical.thumbPosition => dom.TechnicalItem(
        thumbPosition: dom.EmptyPlacement(),
      ),
      model.Technical.doubleTongue => dom.TechnicalItem(
        doubleTongue: dom.EmptyPlacement(),
      ),
      model.Technical.tripleTongue => dom.TechnicalItem(
        tripleTongue: dom.EmptyPlacement(),
      ),
      model.Technical.stopped => dom.TechnicalItem(
        stopped: dom.EmptyPlacementSmufl(),
      ),
      model.Technical.snapPizzicato => dom.TechnicalItem(
        snapPizzicato: dom.EmptyPlacement(),
      ),
      model.Technical.tap => dom.TechnicalItem(tap: dom.Tap(value: '')),
      model.Technical.heel => dom.TechnicalItem(heel: dom.HeelToe()),
      model.Technical.toe => dom.TechnicalItem(toe: dom.HeelToe()),
      model.Technical.fingernails => dom.TechnicalItem(
        fingernails: dom.EmptyPlacement(),
      ),
      model.Technical.brassBend => dom.TechnicalItem(
        brassBend: dom.EmptyPlacement(),
      ),
      model.Technical.flip => dom.TechnicalItem(flip: dom.EmptyPlacement()),
      model.Technical.smear => dom.TechnicalItem(smear: dom.EmptyPlacement()),
      model.Technical.open => dom.TechnicalItem(
        open: dom.EmptyPlacementSmufl(),
      ),
      model.Technical.halfMuted => dom.TechnicalItem(
        halfMuted: dom.EmptyPlacementSmufl(),
      ),
      model.Technical.golpe => dom.TechnicalItem(golpe: dom.EmptyPlacement()),
      model.Technical.otherTechnical => dom.TechnicalItem(
        otherTechnical: dom.OtherPlacementText(value: ''),
      ),
    };

dom.ArticulationsItem _articulationItem(model.Articulation articulation) =>
    switch (articulation) {
      model.Articulation.accent => dom.ArticulationsItem(
        accent: dom.EmptyPlacement(),
      ),
      model.Articulation.strongAccent => dom.ArticulationsItem(
        strongAccent: dom.StrongAccent(),
      ),
      model.Articulation.staccato => dom.ArticulationsItem(
        staccato: dom.EmptyPlacement(),
      ),
      model.Articulation.tenuto => dom.ArticulationsItem(
        tenuto: dom.EmptyPlacement(),
      ),
      model.Articulation.detachedLegato => dom.ArticulationsItem(
        detachedLegato: dom.EmptyPlacement(),
      ),
      model.Articulation.staccatissimo => dom.ArticulationsItem(
        staccatissimo: dom.EmptyPlacement(),
      ),
      model.Articulation.spiccato => dom.ArticulationsItem(
        spiccato: dom.EmptyPlacement(),
      ),
      model.Articulation.scoop => dom.ArticulationsItem(scoop: dom.EmptyLine()),
      model.Articulation.plop => dom.ArticulationsItem(plop: dom.EmptyLine()),
      model.Articulation.doit => dom.ArticulationsItem(doit: dom.EmptyLine()),
      model.Articulation.falloff => dom.ArticulationsItem(
        falloff: dom.EmptyLine(),
      ),
      model.Articulation.breathMark => dom.ArticulationsItem(
        breathMark: dom.BreathMark(value: dom.BreathMarkValue.comma),
      ),
      model.Articulation.caesura => dom.ArticulationsItem(
        caesura: dom.Caesura(value: dom.CaesuraValue.normal),
      ),
      model.Articulation.stress => dom.ArticulationsItem(
        stress: dom.EmptyPlacement(),
      ),
      model.Articulation.unstress => dom.ArticulationsItem(
        unstress: dom.EmptyPlacement(),
      ),
      model.Articulation.softAccent => dom.ArticulationsItem(
        softAccent: dom.EmptyPlacement(),
      ),
      model.Articulation.otherArticulation => dom.ArticulationsItem(
        otherArticulation: dom.OtherPlacementText(value: ''),
      ),
    };

dom.OrnamentsItem _ornamentItem(model.Ornament ornament) => switch (ornament) {
  model.Ornament.trillMark => dom.OrnamentsItem(
    trillMark: dom.EmptyTrillSound(),
  ),
  model.Ornament.turn => dom.OrnamentsItem(turn: dom.HorizontalTurn()),
  model.Ornament.delayedTurn => dom.OrnamentsItem(
    delayedTurn: dom.HorizontalTurn(),
  ),
  model.Ornament.invertedTurn => dom.OrnamentsItem(
    invertedTurn: dom.HorizontalTurn(),
  ),
  model.Ornament.delayedInvertedTurn => dom.OrnamentsItem(
    delayedInvertedTurn: dom.HorizontalTurn(),
  ),
  model.Ornament.verticalTurn => dom.OrnamentsItem(
    verticalTurn: dom.EmptyTrillSound(),
  ),
  model.Ornament.invertedVerticalTurn => dom.OrnamentsItem(
    invertedVerticalTurn: dom.EmptyTrillSound(),
  ),
  model.Ornament.shake => dom.OrnamentsItem(shake: dom.EmptyTrillSound()),
  model.Ornament.wavyLine => dom.OrnamentsItem(
    wavyLine: dom.WavyLine(type: dom.StartStopContinue.start),
  ),
  model.Ornament.mordent => dom.OrnamentsItem(mordent: dom.Mordent()),
  model.Ornament.invertedMordent => dom.OrnamentsItem(
    invertedMordent: dom.Mordent(),
  ),
  model.Ornament.schleifer => dom.OrnamentsItem(
    schleifer: dom.EmptyPlacement(),
  ),
  model.Ornament.haydn => dom.OrnamentsItem(haydn: dom.EmptyTrillSound()),
  model.Ornament.otherOrnament => dom.OrnamentsItem(
    otherOrnament: dom.OtherPlacementText(value: ''),
  ),
};

dom.DynamicsItem _dynamicsItem(model.DynamicMark mark) => switch (mark) {
  model.DynamicMark.p => dom.DynamicsItem(p: dom.Empty()),
  model.DynamicMark.pp => dom.DynamicsItem(pp: dom.Empty()),
  model.DynamicMark.ppp => dom.DynamicsItem(ppp: dom.Empty()),
  model.DynamicMark.pppp => dom.DynamicsItem(pppp: dom.Empty()),
  model.DynamicMark.ppppp => dom.DynamicsItem(ppppp: dom.Empty()),
  model.DynamicMark.pppppp => dom.DynamicsItem(pppppp: dom.Empty()),
  model.DynamicMark.f => dom.DynamicsItem(f: dom.Empty()),
  model.DynamicMark.ff => dom.DynamicsItem(ff: dom.Empty()),
  model.DynamicMark.fff => dom.DynamicsItem(fff: dom.Empty()),
  model.DynamicMark.ffff => dom.DynamicsItem(ffff: dom.Empty()),
  model.DynamicMark.fffff => dom.DynamicsItem(fffff: dom.Empty()),
  model.DynamicMark.ffffff => dom.DynamicsItem(ffffff: dom.Empty()),
  model.DynamicMark.mp => dom.DynamicsItem(mp: dom.Empty()),
  model.DynamicMark.mf => dom.DynamicsItem(mf: dom.Empty()),
  model.DynamicMark.sf => dom.DynamicsItem(sf: dom.Empty()),
  model.DynamicMark.sfp => dom.DynamicsItem(sfp: dom.Empty()),
  model.DynamicMark.sfpp => dom.DynamicsItem(sfpp: dom.Empty()),
  model.DynamicMark.fp => dom.DynamicsItem(fp: dom.Empty()),
  model.DynamicMark.rf => dom.DynamicsItem(rf: dom.Empty()),
  model.DynamicMark.rfz => dom.DynamicsItem(rfz: dom.Empty()),
  model.DynamicMark.sfz => dom.DynamicsItem(sfz: dom.Empty()),
  model.DynamicMark.sffz => dom.DynamicsItem(sffz: dom.Empty()),
  model.DynamicMark.fz => dom.DynamicsItem(fz: dom.Empty()),
  model.DynamicMark.n => dom.DynamicsItem(n: dom.Empty()),
  model.DynamicMark.pf => dom.DynamicsItem(pf: dom.Empty()),
  model.DynamicMark.sfzp => dom.DynamicsItem(sfzp: dom.Empty()),
};
