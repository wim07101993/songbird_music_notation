import 'package:songbird_musicxml/songbird_musicxml.dart';
import 'package:songbird_score/demo.dart';
import 'package:songbird_score/songbird_score.dart' as model;
import 'package:test/test.dart';

/// What a score has to say again when it is saved: everything the reader took
/// from the file it was opened from.
///
/// Opened, saved and opened again, a score should be the score it was. Where
/// the writer leaves out something the reader takes in, the first save is the
/// one that loses it, and nothing looks wrong until the file is opened again:
/// a rest that has lost its triplet pushes every note after it along, and two
/// slurs that meet on a note come back as one slur from that note to itself.
void main() {
  MusicXmlReadResult read(String measures) =>
      const MusicXmlReader().readDocument(
        MusicXmlDocument.parse('''
<score-partwise version="4.0">
  <part-list><score-part id="P1"><part-name>Piano</part-name></score-part></part-list>
  <part id="P1">$measures</part>
</score-partwise>
'''),
      );

  MusicXmlReadResult reopen(model.Score score) =>
      const MusicXmlReader().readDocument(
        MusicXmlDocument.parse(const MusicXmlWriter().write(score)),
      );

  String attributes({int beats = 4, int divisions = 12, String more = ''}) =>
      '''
<attributes><divisions>$divisions</divisions>
  <time><beats>$beats</beats><beat-type>4</beat-type></time>$more
</attributes>''';

  const triplet =
      '<time-modification><actual-notes>3</actual-notes>'
      '<normal-notes>2</normal-notes></time-modification>';

  /// A note of [duration] twelfths of a quarter, with whatever else the file
  /// says about it in the order the format wants it.
  String note(
    String step,
    int octave,
    int duration,
    String type, {
    bool chord = false,
    String tie = '',
    int voice = 1,
    String ratio = '',
    int? staff,
    String notations = '',
  }) =>
      '<note>${chord ? '<chord/>' : ''}'
      '<pitch><step>$step</step><octave>$octave</octave></pitch>'
      '<duration>$duration</duration>$tie<voice>$voice</voice>'
      '<type>$type</type>$ratio'
      '${staff == null ? '' : '<staff>$staff</staff>'}'
      '${notations.isEmpty ? '' : '<notations>$notations</notations>'}'
      '</note>';

  String rest(
    int duration,
    String type, {
    String ratio = '',
    String notations = '',
  }) =>
      '<note><rest/><duration>$duration</duration><voice>1</voice>'
      '<type>$type</type>$ratio'
      '${notations.isEmpty ? '' : '<notations>$notations</notations>'}'
      '</note>';

  List<model.Chord> chordsOf(model.Score score) => [
    for (final measure in score.parts.single.measures)
      ...measure.eventsInOrder.whereType<model.Chord>(),
  ];

  group('a rest inside a triplet', () {
    // 2/4: a triplet of an eighth rest and two eighths, then a quarter.
    final source =
        '<measure number="1">${attributes(beats: 2)}'
        '${rest(4, 'eighth', ratio: triplet)}'
        '${note('E', 4, 4, 'eighth', ratio: triplet)}'
        '${note('G', 4, 4, 'eighth', ratio: triplet)}'
        '${note('C', 5, 12, 'quarter')}</measure>';

    test('leaves the notes after it where they were', () {
      final before = read(source).score;
      final after = reopen(before).score;
      final expected = [
        model.Fraction(1, 12),
        model.Fraction(1, 6),
        model.Fraction(1, 4),
      ];
      expect([for (final chord in chordsOf(before)) chord.position], expected);
      expect([for (final chord in chordsOf(after)) chord.position], expected);

      final measure = after.parts.single.measures.single;
      expect(measure.writtenDuration, model.Fraction(1, 2));
      final silence = measure.events.whereType<model.Rest>().single;
      expect(silence.duration, model.Fraction(1, 12));
      expect(silence.rhythm.timeModification.actualNotes, 3);
    });
  });

  test('a rest keeps the fermata over it', () {
    final before = read(
      '<measure number="1">${attributes()}${note('C', 5, 24, 'half')}'
      '${rest(24, 'half', notations: '<fermata type="inverted">angled</fermata>')}'
      '</measure>',
    ).score;
    for (final score in [before, reopen(before).score]) {
      final fermata = score.parts.single.measures.single.events
          .whereType<model.Rest>()
          .single
          .fermatas
          .single;
      expect(fermata.shape, model.FermataShape.angled);
      expect(fermata.placement, model.Placement.below);
    }
  });

  test('words keep the face they are printed in', () {
    final before = read(
      '''
<measure number="1">${attributes()}
  <direction placement="above"><direction-type>
    <words font-style="italic" font-weight="bold" font-size="9.5">dolce</words>
  </direction-type></direction>
  ${note('C', 5, 48, 'whole')}
</measure>''',
    ).score;
    for (final score in [before, reopen(before).score]) {
      final words = score.parts.single.measures.single.directions.single.types
          .whereType<model.WordsDirection>()
          .single;
      expect(words.text, 'dolce');
      expect(words.fontStyle, 'italic');
      expect(words.fontWeight, 'bold');
      expect(words.fontSize, 9.5);
    }
  });

  test('a chord that is not to be spread keeps its bracket', () {
    final before = read(
      '<measure number="1">${attributes()}'
      '${note('C', 4, 48, 'whole', notations: '<non-arpeggiate type="bottom"/>')}'
      '${note('G', 4, 48, 'whole', chord: true, notations: '<non-arpeggiate type="top"/>')}'
      '</measure>',
    ).score;
    for (final score in [before, reopen(before).score]) {
      final chord = chordsOf(score).single;
      expect(chord.nonArpeggiate, isTrue);
      expect(chord.arpeggiate, isFalse);
    }
  });

  test('a chord symbol stays on the staff it was written for', () {
    final before = read(
      '<measure number="1">'
      '${attributes(more: '<staves>2</staves>')}'
      '<harmony><root><root-step>C</root-step></root><kind>major</kind>'
      '<staff>2</staff></harmony>'
      '${note('C', 5, 48, 'whole', staff: 1)}'
      '<backup><duration>48</duration></backup>'
      '${note('C', 3, 48, 'whole', voice: 2, staff: 2)}</measure>',
    ).score;
    for (final score in [before, reopen(before).score]) {
      final harmony = score.parts.single.measures.single.events
          .whereType<model.Harmony>()
          .single;
      expect(harmony.staff, 2);
    }
  });

  test('a tuplet keeps its hidden number, its side and what it counts', () {
    // A triplet inside a triplet: each note is a ninth of a half note, and
    // the bracket over the three of them still says 3.
    const nested =
        '<time-modification><actual-notes>9</actual-notes>'
        '<normal-notes>4</normal-notes></time-modification>';
    const counted = '''
<tuplet type="start">
  <tuplet-actual><tuplet-number>3</tuplet-number></tuplet-actual>
  <tuplet-normal><tuplet-number>2</tuplet-number></tuplet-normal>
</tuplet>''';
    final before = read(
      '<measure number="1">${attributes(beats: 1, divisions: 18)}'
      '${note('E', 4, 6, 'eighth', ratio: triplet, notations: '<tuplet type="start" bracket="no" show-number="none" placement="below"/>')}'
      '${note('G', 4, 6, 'eighth', ratio: triplet)}'
      '${note('B', 4, 6, 'eighth', ratio: triplet, notations: '<tuplet type="stop"/>')}'
      '</measure>'
      '<measure number="2">'
      '${note('E', 4, 4, 'eighth', ratio: nested, notations: counted)}'
      '${note('G', 4, 4, 'eighth', ratio: nested)}'
      '${note('B', 4, 4, 'eighth', ratio: nested, notations: '<tuplet type="stop"/>')}'
      '</measure>',
    ).score;
    for (final score in [before, reopen(before).score]) {
      final tuplets = score.parts.single.spanners
          .whereType<model.Tuplet>()
          .toList();
      expect(tuplets, hasLength(2));
      expect(tuplets.first.showNumber, isFalse);
      expect(tuplets.first.placement, model.Placement.below);
      expect(tuplets.first.bracket, isFalse);
      expect(tuplets.last.showNumber, isTrue);
      expect(tuplets.last.placement, model.Placement.above);
      expect((tuplets.last.actualNotes, tuplets.last.normalNotes), (3, 2));
    }
  });

  test('a tablature staff keeps how its strings are tuned', () {
    const strings = [
      ('E', 2),
      ('A', 2),
      ('D', 3),
      ('G', 3),
      ('B', 3),
      ('E', 4),
    ];
    String tuning(int line, String step, int octave) =>
        '''
<staff-tuning line="$line"><tuning-step>$step</tuning-step>
  ${line == 5 ? '<tuning-alter>-1</tuning-alter>' : ''}
  <tuning-octave>$octave</tuning-octave></staff-tuning>''';
    final details =
        '''
<clef><sign>TAB</sign><line>5</line></clef>
<staff-details show-frets="letters" print-spacing="no">
  <staff-type>alternate</staff-type><staff-lines>6</staff-lines>
  ${[for (final (index, (step, octave)) in strings.indexed) tuning(index + 1, step, octave)].join()}
  <capo>2</capo><staff-size>80</staff-size>
</staff-details>''';
    final before = read(
      '<measure number="1">${attributes(more: details)}'
      '${note('E', 3, 48, 'whole')}</measure>',
    ).score;
    for (final score in [before, reopen(before).score]) {
      final details = score.parts.single.contextAtMeasure(0).detailsFor(1);
      expect(details.staffLines, 6);
      expect(details.capo, 2);
      expect(details.staffSize, 80);
      expect(details.showFrets, 'letters');
      expect(details.staffType, 'alternate');
      expect(details.printSpacing, isFalse);
      expect(
        [
          for (final tuning in details.tunings)
            '${tuning.line}${tuning.step}${tuning.octave}/${tuning.alter}',
        ],
        ['1E2/0.0', '2A2/0.0', '3D3/0.0', '4G3/0.0', '5B3/-1.0', '6E4/0.0'],
      );
    }
  });

  test('every note of a chord keeps the side its tie is bowed to', () {
    const start = '<tie type="start"/>';
    const stop = '<tie type="stop"/>';
    final before = read(
      '<measure number="1">${attributes()}'
      '${note('C', 4, 24, 'half', tie: start, notations: '<tied type="start" orientation="under"/>')}'
      '${note('E', 4, 24, 'half', chord: true, tie: start, notations: '<tied type="start" orientation="over" placement="above" line-type="dashed"/>')}'
      '${note('C', 4, 24, 'half', tie: stop, notations: '<tied type="stop"/>')}'
      '${note('E', 4, 24, 'half', chord: true, tie: stop, notations: '<tied type="stop"/>')}'
      '</measure>',
    ).score;
    for (final score in [before, reopen(before).score]) {
      final ties = {
        for (final tie in score.parts.single.spanners.whereType<model.Tie>())
          (tie.start as model.Chord).notes[tie.startNoteIndex].pitch!.step: tie,
      };
      expect(ties[model.Step.c]!.orientation, model.LineOrientation.under);
      expect(ties[model.Step.e]!.orientation, model.LineOrientation.over);
      expect(ties[model.Step.e]!.placement, model.Placement.above);
      expect(ties[model.Step.e]!.lineStyle, model.LineStyle.dashed);
    }
  });

  group('slurs', () {
    /// Each slur of [score] as the notes it runs between.
    List<String> slursOf(model.Score score) {
      String name(model.MusicalEvent event) {
        final chord = event as model.Chord;
        return '${chord.notes.first.pitch}'
            '${chord.isGrace ? ' grace' : ''}@${chord.position}';
      }

      return [
        for (final slur in score.parts.single.spanners.whereType<model.Slur>())
          '${name(slur.start)} to ${name(slur.end)}',
      ]..sort();
    }

    test('that meet on one note are still two slurs', () {
      const start = '<slur type="start" number="1"/>';
      const stop = '<slur type="stop" number="1"/>';
      final before = read(
        '<measure number="1">${attributes()}'
        '${note('C', 4, 12, 'quarter', notations: start)}'
        '${note('D', 4, 12, 'quarter', notations: '$stop$start')}'
        '${note('E', 4, 12, 'quarter', notations: '$stop$start')}'
        '${note('F', 4, 12, 'quarter', notations: stop)}</measure>',
      );
      expect(before.warnings, isEmpty);
      const expected = [
        'C4@0 to D4@1/4',
        'D4@1/4 to E4@1/2',
        'E4@1/2 to F4@3/4',
      ];
      expect(slursOf(before.score), expected);

      final after = reopen(before.score);
      expect(after.warnings, isEmpty);
      expect(slursOf(after.score), expected);
    });

    test('of a voice that moves between the staves keep their ends', () {
      // The left hand carries a line up into the right hand's staff twice in
      // one measure, each time under a slur. Written a staff at a time, the
      // voice was torn in two, and the ends of its slurs were read back in an
      // order that paired the first beginning with the second ending.
      String crossing(String step, int octave, int staff, String notations) =>
          note(
            step,
            octave,
            12,
            'quarter',
            voice: 2,
            staff: staff,
            notations: notations,
          );
      const start = '<slur type="start" number="1"/>';
      const stop = '<slur type="stop" number="1"/>';
      const grandStaff = '''
<staves>2</staves>
<clef number="1"><sign>G</sign><line>2</line></clef>
<clef number="2"><sign>F</sign><line>4</line></clef>''';
      final before = read(
        '<measure number="1">${attributes(more: grandStaff)}'
        '${note('G', 5, 48, 'whole', staff: 1)}'
        '<backup><duration>48</duration></backup>'
        '${crossing('G', 3, 2, start)}${crossing('B', 4, 1, stop)}'
        '${crossing('A', 3, 2, start)}${crossing('C', 5, 1, stop)}'
        '</measure>',
      );
      expect(before.warnings, isEmpty);
      const expected = ['A3@1/2 to C5@3/4', 'G3@0 to B4@1/4'];
      expect(slursOf(before.score), expected);

      final after = reopen(before.score);
      expect(after.warnings, isEmpty);
      expect(slursOf(after.score), expected);
      expect(
        [
          for (final chord in chordsOf(after.score))
            if (chord.voice == 2) (chord.position, chord.staff),
        ],
        [
          (model.Fraction.zero, 2),
          (model.Fraction(1, 4), 1),
          (model.Fraction(1, 2), 2),
          (model.Fraction(3, 4), 1),
        ],
      );
    });

    test('that meet on a note of the right hand are still two '
        'where the first comes up from the left', () {
      // The right hand is written first, so the slur from the left hand is
      // ended before the file has begun it, on the note the next one begins
      // on. Both are number 1. The beginning took the end that stood beside
      // it: a slur from the note to itself, and one from the left hand to
      // the end of the other.
      const start = '<slur type="start" number="1"/>';
      const stop = '<slur type="stop" number="1"/>';
      const grandStaff = '''
<staves>2</staves>
<clef number="1"><sign>G</sign><line>2</line></clef>
<clef number="2"><sign>F</sign><line>4</line></clef>''';
      const toTheStart = '<backup><duration>48</duration></backup>';
      final before = read(
        '<measure number="1">${attributes(more: grandStaff)}'
        '${note('G', 5, 24, 'half', staff: 1)}'
        '${note('A', 5, 24, 'half', staff: 1, notations: '$stop$start')}'
        '$toTheStart'
        '${note('C', 3, 24, 'half', voice: 2, staff: 2, notations: start)}'
        '${note('D', 3, 24, 'half', voice: 2, staff: 2)}</measure>'
        '<measure number="2">'
        '${note('B', 5, 48, 'whole', staff: 1, notations: stop)}$toTheStart'
        '${note('E', 3, 48, 'whole', voice: 2, staff: 2)}</measure>',
      );
      expect(before.warnings, isEmpty);
      const expected = ['A5@1/2 to B5@0', 'C3@0 to A5@1/2'];
      expect(slursOf(before.score), expected);

      final after = reopen(before.score);
      expect(after.warnings, isEmpty);
      expect(slursOf(after.score), expected);
    });

    test('that meet on a chord are still two where one of its notes '
        'begins the second before another ends the first', () {
      const start = '<slur type="start" number="1"/>';
      const stop = '<slur type="stop" number="1"/>';
      final before = read(
        '<measure number="1">${attributes()}'
        '${note('C', 4, 12, 'quarter', notations: start)}'
        '${note('E', 4, 12, 'quarter', notations: start)}'
        '${note('G', 4, 12, 'quarter', chord: true, notations: stop)}'
        '${note('C', 5, 24, 'half', notations: stop)}</measure>',
      );
      expect(before.warnings, isEmpty);
      const expected = ['C4@0 to E4@1/4', 'E4@1/4 to C5@1/2'];
      expect(slursOf(before.score), expected);

      final after = reopen(before.score);
      expect(after.warnings, isEmpty);
      expect(slursOf(after.score), expected);
    });

    test('that lie one over the other are told apart in the file, '
        'though the score numbers them alike', () {
      // A slur made in code is number 1 unless it is told otherwise. Two of
      // that number at once are one slur to whoever reads the file.
      final chords = [
        for (final (index, pitch) in ['C4', 'D4', 'E4', 'F4'].indexed)
          model.Chord(
            position: model.Fraction(index, 4),
            rhythm: const model.RhythmicDuration(model.NoteType.quarter),
            notes: [model.Note(pitch: model.Pitch.parse(pitch))],
          ),
      ];
      final part = model.Part(id: 'P1', name: 'Flute')
        ..measures.add(model.Measure(number: '1', events: chords))
        ..spanners.addAll([
          model.Slur(start: chords[0], end: chords[3]),
          model.Slur(start: chords[1], end: chords[2]),
        ]);

      final after = reopen(model.Score(parts: [part]));
      expect(after.warnings, isEmpty);
      expect(slursOf(after.score), ['C4@0 to F4@3/4', 'D4@1/4 to E4@1/2']);
    });
  });

  test('a tremolo is written once however often the score is saved', () {
    final before = read(
      '<measure number="1">${attributes()}'
      '${note('C', 5, 48, 'whole', notations: '<ornaments><tremolo type="single">2</tremolo></ornaments>')}'
      '</measure>',
    ).score;
    var score = before;
    for (var save = 0; save < 3; save++) {
      final chord = chordsOf(score).single;
      expect(chord.ornaments, isEmpty, reason: 'save $save');
      expect(chord.tremolo!.marks, 2);
      expect(chord.tremolo!.kind, model.TremoloKind.single);
      score = reopen(score).score;
    }
    expect(
      '<tremolo'.allMatches(const MusicXmlWriter().write(before)),
      hasLength(1),
    );
  });

  group('a direction the model has no name for', () {
    // The dashes that carry a "cresc." along are not something the model
    // interprets: it keeps that they were there and nothing it could write
    // them from.
    const dashes = '''
<direction placement="below"><direction-type>
  <dashes type="stop" number="1"/>
</direction-type></direction>''';

    test('leaves no empty direction behind in the file', () {
      final score = read(
        '<measure number="1">${attributes()}'
        '${note('C', 5, 24, 'half')}$dashes${note('D', 5, 24, 'half')}'
        '</measure>',
      ).score;
      final document = MusicXmlDocument.parse(
        const MusicXmlWriter().write(score),
      );
      final directions = [
        for (final item
            in document.toPartwise().part.single.measure.single.items)
          ?item.direction,
      ];
      // A <direction> has to hold at least one <direction-type>.
      expect(
        directions.where((direction) => direction.directionType.isEmpty),
        isEmpty,
      );
    });

    test('still hands on the playback it carried', () {
      final before = read(
        '''
<measure number="1">${attributes()}
  ${note('C', 5, 24, 'half')}
  <direction><direction-type>
    <dashes type="stop" number="1"/>
  </direction-type><sound tempo="96"/></direction>
  ${note('D', 5, 24, 'half')}
</measure>''',
      ).score;
      final after = reopen(before).score;
      final direction = after.parts.single.measures.single.directions.single;
      expect(direction.sound?.tempo, 96);
      expect(direction.position, model.Fraction(1, 2));
    });
  });

  group('a barline', () {
    test('is written on the side of the measure it is kept on', () {
      // Built rather than read: a barline put in a measure's left slot says
      // where it is by being there, whatever its own location was left at.
      final score = model.Score(
        parts: [
          model.Part(
            id: 'P1',
            name: 'Piano',
            measures: [
              model.Measure(
                number: '1',
                leftBarline: model.Barline(
                  style: model.BarStyle.heavyLight,
                  repeat: const model.Repeat(
                    direction: model.RepeatDirection.forward,
                  ),
                  ending: const model.Ending(
                    numbers: [1],
                    type: model.EndingType.start,
                  ),
                ),
                rightBarline: model.Barline(
                  location: model.BarlineLocation.left,
                  style: model.BarStyle.lightHeavy,
                  repeat: const model.Repeat(
                    direction: model.RepeatDirection.backward,
                  ),
                ),
                events: [
                  model.Chord(
                    position: model.Fraction.zero,
                    notes: [
                      model.Note(pitch: const model.Pitch(model.Step.c, 5)),
                    ],
                    rhythm: const model.RhythmicDuration(model.NoteType.whole),
                  ),
                ],
              ),
            ],
          ),
        ],
      );
      final measure = reopen(score).score.parts.single.measures.single;
      expect(
        measure.leftBarline?.repeat?.direction,
        model.RepeatDirection.forward,
      );
      expect(measure.leftBarline?.ending?.type, model.EndingType.start);
      expect(
        measure.rightBarline?.repeat?.direction,
        model.RepeatDirection.backward,
      );
    });

    test('of the showcase is where the showcase put it', () {
      List<String> barlinesOf(model.Score score) => [
        for (final part in score.parts)
          for (final (index, measure) in part.measures.indexed)
            for (final (side, barline) in [
              ('left', measure.leftBarline),
              ('right', measure.rightBarline),
            ])
              if (barline != null)
                [
                  '${part.id} $index $side ${barline.style.name}',
                  barline.repeat?.direction.name,
                  barline.ending?.type.name,
                ].join(' '),
      ];
      final showcase = buildShowcaseScore();
      final barlines = barlinesOf(showcase);
      expect(barlines.where((line) => line.contains(' left ')), isNotEmpty);
      expect(barlinesOf(reopen(showcase).score), barlines);
    });

    test('in the middle of a measure stays in the middle', () {
      final before = read(
        '<measure number="1">${attributes()}'
        '${note('C', 5, 24, 'half')}'
        '<barline location="middle"><bar-style>dashed</bar-style></barline>'
        '${note('D', 5, 24, 'half')}</measure>',
      ).score;
      for (final score in [before, reopen(before).score]) {
        final barline = score.parts.single.measures.single.rightBarline!;
        expect(barline.location, model.BarlineLocation.middle);
        expect(barline.style, model.BarStyle.dashed);
      }
    });
  });

  test('a chord keeps how it is to be played', () {
    final before = read(
      '<measure number="1">${attributes()}'
      '${note('C', 5, 24, 'half', notations: '<technical><up-bow/><stopped/>'
          '<fingering>2</fingering></technical>')}'
      '${note('D', 5, 24, 'half', notations: '<technical><down-bow/>'
          '<snap-pizzicato/></technical>')}'
      '</measure>',
    ).score;
    for (final score in [before, reopen(before).score]) {
      final chords = chordsOf(score);
      expect(
        chords.first.technicals,
        unorderedEquals([
          model.Technical.upBow,
          model.Technical.stopped,
          model.Technical.fingering,
        ]),
      );
      expect(chords.first.notes.single.fingering, '2');
      expect(
        chords.last.technicals,
        unorderedEquals([
          model.Technical.downBow,
          model.Technical.snapPizzicato,
        ]),
      );
    }
  });

  group('a way of playing a note that is written with a value', () {
    // Each is said of the half note it is written on, and nothing of it was
    // kept but its name: that there was a bend, not how far.
    model.Score scoreWith(String first, [String second = '']) => read(
      '<measure number="1">${attributes()}'
      '${note('C', 5, 24, 'half', notations: '<technical>$first</technical>')}'
      '${note('D', 5, 24, 'half', notations: second.isEmpty ? '' : '<technical>$second</technical>')}'
      '</measure>',
    ).score;

    /// What [check] is told of [before], it is told again of the score that
    /// comes back from a save.
    void beforeAndAfterASave(
      model.Score before,
      void Function(List<model.Chord> chords) check,
    ) {
      check(chordsOf(before));
      check(chordsOf(reopen(before).score));
    }

    test('a string keeps how far it is bent and let back', () {
      final before = scoreWith(
        '''
<bend shape="curved"><bend-alter>2</bend-alter></bend>
<bend><bend-alter>-2</bend-alter><release/></bend>''',
        '<bend><bend-alter>0.5</bend-alter><pre-bend/>'
            '<with-bar>scoop</with-bar></bend>',
      );
      beforeAndAfterASave(before, (chords) {
        final [bend, release] = chords.first.notes.single.bends;
        expect(bend.semitones, 2);
        expect(bend.release, isFalse);
        expect(bend.shape, model.BendShape.curved);
        expect(release.semitones, -2);
        expect(release.release, isTrue);
        expect(release.shape, isNull);

        final withBar = chords.last.notes.single.bends.single;
        expect(withBar.semitones, 0.5);
        expect(withBar.preBend, isTrue);
        expect(withBar.withBar, 'scoop');
        expect(bend.withBar, isNull);

        // The chord goes on naming what its note does, as it did before
        // there was anything more to know of it.
        expect(chords.first.technicals, contains(model.Technical.bend));
      });
    });

    test('a bend with the bar keeps that it is, without a word for it', () {
      final before = scoreWith(
        '<bend><bend-alter>-1</bend-alter><with-bar/></bend>',
      );
      beforeAndAfterASave(before, (chords) {
        expect(chords.first.notes.single.bends.single.withBar, '');
      });
    });

    test('a hole keeps how far it is covered, and which hole it is', () {
      final before = scoreWith(
        '''
<hole><hole-type>thumb</hole-type>
  <hole-closed location="bottom">half</hole-closed>
  <hole-shape>square</hole-shape></hole>''',
        '<hole><hole-closed>yes</hole-closed></hole>',
      );
      beforeAndAfterASave(before, (chords) {
        final half = chords.first.notes.single.hole!;
        expect(half.openness, model.Openness.half);
        expect(half.closedHalf, model.ClosedHalf.bottom);
        expect(half.type, 'thumb');
        expect(half.shape, 'square');

        final closed = chords.last.notes.single.hole!;
        expect(closed.openness, model.Openness.closed);
        expect(closed.closedHalf, isNull);
        expect(closed.type, isNull);
        expect(closed.shape, isNull);
      });
    });

    test('an arrow keeps the way it points and how it is drawn', () {
      final before = scoreWith(
        '''
<arrow smufl="arrowBlackUp">
  <arrow-direction>left right</arrow-direction>
  <arrow-style>hollow</arrow-style><arrowhead/></arrow>''',
        '<arrow><circular-arrow>anticlockwise</circular-arrow></arrow>',
      );
      beforeAndAfterASave(before, (chords) {
        final straight = chords.first.notes.single.arrow!;
        expect(straight.direction, model.ArrowDirection.leftRight);
        expect(straight.style, model.ArrowStyle.hollow);
        expect(straight.headOnly, isTrue);
        expect(straight.rotation, isNull);
        expect(straight.smuflGlyph, 'arrowBlackUp');

        final circular = chords.last.notes.single.arrow!;
        expect(circular.rotation, model.ArrowRotation.anticlockwise);
        expect(circular.direction, isNull);
        expect(circular.headOnly, isFalse);
      });
    });

    test('a handbell keeps how it is rung', () {
      final before = scoreWith(
        '<handbell>martellato lift</handbell>',
        '<handbell>swing</handbell>',
      );
      beforeAndAfterASave(before, (chords) {
        expect(
          chords.first.notes.single.handbell,
          model.HandbellTechnique.martellatoLift,
        );
        expect(
          chords.last.notes.single.handbell,
          model.HandbellTechnique.swing,
        );
      });
    });

    test('a harmon mute keeps how far its stem is covered', () {
      final before = scoreWith(
        '''
<harmon-mute>
  <harmon-closed location="left">half</harmon-closed></harmon-mute>''',
        '<harmon-mute><harmon-closed>no</harmon-closed></harmon-mute>',
      );
      beforeAndAfterASave(before, (chords) {
        final half = chords.first.notes.single.harmonMute!;
        expect(half.openness, model.Openness.half);
        expect(half.closedHalf, model.ClosedHalf.left);
        final open = chords.last.notes.single.harmonMute!;
        expect(open.openness, model.Openness.open);
        expect(open.closedHalf, isNull);
      });
    });

    test('a tap keeps its sign and the hand it is for', () {
      final before = scoreWith('<tap hand="right">T</tap>', '<tap/>');
      beforeAndAfterASave(before, (chords) {
        final signed = chords.first.notes.single.tap!;
        expect(signed.text, 'T');
        expect(signed.hand, model.Hand.right);
        final plain = chords.last.notes.single.tap!;
        expect(plain.text, isEmpty);
        expect(plain.hand, isNull);
        expect(chords.last.technicals, [model.Technical.tap]);
      });
    });

    test('one the format has no name for keeps what is printed for it', () {
      final before = scoreWith(
        '<other-technical>vib.</other-technical>',
        '<other-technical smufl="guitarShake"/>',
      );
      beforeAndAfterASave(before, (chords) {
        final words = chords.first.notes.single.otherTechnical!;
        expect(words.text, 'vib.');
        expect(words.smuflGlyph, isNull);
        final sign = chords.last.notes.single.otherTechnical!;
        expect(sign.text, isEmpty);
        expect(sign.smuflGlyph, 'guitarShake');
      });
    });

    test('it stays with the note of a chord it was written on', () {
      // The tap is on the E, the second note the file writes of the chord.
      final before = read(
        '<measure number="1">${attributes()}'
        '${note('C', 5, 48, 'whole')}'
        '${note('E', 5, 48, 'whole', chord: true, notations: '<technical><tap>+</tap></technical>')}'
        '</measure>',
      ).score;
      beforeAndAfterASave(before, (chords) {
        final [c, e] = chords.single.sortedNotes;
        expect(c.tap, isNull);
        expect(e.tap!.text, '+');
        expect(chords.single.technicals, [model.Technical.tap]);
      });
    });
  });

  group('a hammer-on and a pull-off', () {
    // E up to F sharp and back down, on the one string: the F sharp ends the
    // hammer-on and begins the pull-off.
    String onString(String technical) =>
        '<technical>$technical<string>1</string></technical>';
    final source =
        '<measure number="1">${attributes()}'
        '${note('E', 5, 12, 'quarter', notations: onString('<hammer-on type="start" number="1" placement="above">H</hammer-on>'))}'
        '${note('F', 5, 12, 'quarter', notations: onString('<hammer-on type="stop" number="1"/><pull-off type="start" number="1">P</pull-off>'))}'
        '${note('E', 5, 12, 'quarter', notations: onString('<pull-off type="stop" number="1"/>'))}'
        '${note('D', 5, 12, 'quarter', notations: onString('<hammer-on type="start" number="2"/>'))}'
        '</measure>'
        '<measure number="2">'
        '${note('E', 5, 48, 'whole', notations: onString('<hammer-on type="stop" number="2"/>'))}'
        '</measure>';

    /// Each of them in [score] as the notes it runs between and what is
    /// written over it.
    List<String> joinsOf(model.Score score) => [
      for (final spanner in score.parts.single.spanners)
        if (spanner
            case model.HammerOn(
                  :final startNoteIndex,
                  :final endNoteIndex,
                  :final text,
                  :final placement,
                ) ||
                model.PullOff(
                  :final startNoteIndex,
                  :final endNoteIndex,
                  :final text,
                  :final placement,
                ))
          [
            spanner.runtimeType,
            (spanner.start as model.Chord).notes[startNoteIndex].pitch,
            'to',
            (spanner.end as model.Chord).notes[endNoteIndex].pitch,
            spanner.number,
            text,
            placement?.name,
          ].join(' '),
    ];

    test('join the notes they run between', () {
      final result = read(source);
      expect(result.warnings, isEmpty);
      expect(joinsOf(result.score), [
        'HammerOn E5 to F5 1 H above',
        'PullOff F5 to E5 1 P null',
        // Over a barline, and with the letter left to whoever draws it.
        'HammerOn D5 to E5 2 null null',
      ]);
    });

    test('are still there after a save', () {
      final before = read(source).score;
      final after = reopen(before);
      expect(after.warnings, isEmpty);
      expect(joinsOf(after.score), joinsOf(before));
    });
  });

  test('syllables that share a note are still apart after a save', () {
    // "glo-ria in": the last syllable of one word and the whole of the next
    // are sung to the one note, with the sign that says so between them.
    final before = read('''
<measure number="1">${attributes()}
  <note><pitch><step>C</step><octave>5</octave></pitch>
    <duration>48</duration><voice>1</voice><type>whole</type>
    <lyric number="1"><syllabic>end</syllabic><text>ria</text>
      <elision>_</elision><syllabic>begin</syllabic><text>in</text>
      <elision/><text>ex</text><extend/></lyric>
  </note>
</measure>''').score;
    for (final score in [before, reopen(before).score]) {
      final lyric = chordsOf(score).single.lyrics.single;
      expect(lyric.text, 'ria');
      expect(lyric.syllabic, model.Syllabic.end);
      expect(lyric.elision, '_');
      final [second, third] = lyric.joinedSyllables;
      expect(second.text, 'in');
      expect(second.syllabic, model.Syllabic.begin);
      // No sign is named for this one, and none is made up for the file.
      expect(second.elision, isEmpty);
      expect(third.text, 'ex');
      expect(third.syllabic, model.Syllabic.single);
      expect(third.elision, isNull);
      expect(lyric.printedText, 'ria_in\u203Fex');
      expect(lyric.extend, isTrue);
    }
  });

  test('a grace note on the other staff still leads into its note', () {
    // The left hand's grace note is slurred up into the right hand's first
    // note. Both are at the start of the measure, and the grace note comes
    // first: it takes no time, and written after the note it would stand at
    // the end of it.
    const grandStaff = '''
<staves>2</staves>
<clef number="1"><sign>G</sign><line>2</line></clef>
<clef number="2"><sign>F</sign><line>4</line></clef>''';
    final before = read(
      '''
<measure number="1">${attributes(beats: 2, more: grandStaff)}
  <note><grace slash="yes"/><pitch><step>G</step><octave>3</octave></pitch>
    <voice>1</voice><type>eighth</type><staff>2</staff>
    <notations><slur type="start" number="1"/></notations></note>
  ${note('G', 4, 24, 'half', staff: 1, notations: '<slur type="stop" number="1"/>')}
  <backup><duration>24</duration></backup>
  <note><rest/><duration>24</duration><voice>2</voice><staff>2</staff></note>
</measure>''',
    );
    expect(before.warnings, isEmpty);
    for (final score in [before.score, reopen(before.score).score]) {
      final grace = chordsOf(score).singleWhere((chord) => chord.isGrace);
      expect(grace.position, model.Fraction.zero);
      final slur = score.parts.single.spanners.whereType<model.Slur>().single;
      expect(identical(slur.start, grace), isTrue);
      expect((slur.end as model.Chord).notes.single.pitch.toString(), 'G4');
    }
  });

  test('words keep the spaces they are set with', () {
    // A pretty-printed file is one that has been given line breaks and
    // indentation, which is not a licence to take them out of the text.
    final before = read(
      '''
<measure number="1">${attributes()}
  <direction placement="above"><direction-type>
    <words>dolce  e  leggiero</words>
  </direction-type></direction>
  <note><pitch><step>C</step><octave>5</octave></pitch><duration>48</duration>
    <voice>1</voice><type>whole</type>
    <lyric number="1"><syllabic>single</syllabic><text>la  la</text></lyric>
  </note>
</measure>''',
    ).score;
    for (final score in [before, reopen(before).score]) {
      final measure = score.parts.single.measures.single;
      final words = measure.events
          .whereType<model.Direction>()
          .single
          .types
          .whereType<model.WordsDirection>()
          .single;
      expect(words.text, 'dolce  e  leggiero');
      expect(chordsOf(score).single.lyrics.single.text, 'la  la');
    }
  });

  test('a key keeps saying that it has no mode', () {
    // What a percussion part is given: no sharps or flats, and not C major.
    const noMode = '<key><fifths>0</fifths><mode>none</mode></key>';
    final before = read(
      '<measure number="1">${attributes(more: noMode)}'
      '${note('C', 5, 48, 'whole')}</measure>',
    ).score;
    for (final score in [before, reopen(before).score]) {
      final key = score.parts.single.measures.single.attributesOrNull!.keys;
      expect(key[model.allStaves]?.mode, model.Mode.none);
    }
  });

  test('a barline keeps the wings of its repeat and the fermatas on it', () {
    const closing = '''
<barline location="right"><bar-style>light-heavy</bar-style>
  <fermata type="upright"/><fermata type="inverted"/>
  <repeat direction="backward" winged="curved"/>
</barline>''';
    final before = read(
      '<measure number="1">${attributes()}'
      '${note('C', 5, 48, 'whole')}$closing</measure>',
    ).score;
    for (final score in [before, reopen(before).score]) {
      final barline = score.parts.single.measures.single.rightBarline!;
      expect(barline.repeat?.winged, 'curved');
      expect(
        [for (final fermata in barline.fermatas) fermata.placement],
        [model.Placement.above, model.Placement.below],
      );
    }
  });

  group('what a file says before its first note', () {
    const source = '''
<score-partwise version="4.0">
  <defaults>
    <scaling><millimeters>7</millimeters><tenths>40</tenths></scaling>
    <page-layout><page-height>1700</page-height><page-width>1200</page-width>
      <page-margins type="odd"><left-margin>90</left-margin>
        <right-margin>60</right-margin><top-margin>70</top-margin>
        <bottom-margin>75</bottom-margin></page-margins>
      <page-margins type="even"><left-margin>60</left-margin>
        <right-margin>90</right-margin><top-margin>70</top-margin>
        <bottom-margin>75</bottom-margin></page-margins>
    </page-layout>
    <system-layout>
      <system-margins><left-margin>20</left-margin>
        <right-margin>5</right-margin></system-margins>
      <system-distance>120</system-distance>
      <top-system-distance>65</top-system-distance>
    </system-layout>
    <staff-layout><staff-distance>85</staff-distance></staff-layout>
    <music-font font-family="Maestro,engraved" font-size="18"/>
    <word-font font-family="Times New Roman" font-size="9"/>
    <lyric-font font-family="Book Antiqua" font-size="10"/>
  </defaults>
  <credit page="1">
    <credit-words justify="center" valign="top">Ave Maria</credit-words>
  </credit>
  <credit page="1">
    <credit-words>Words and Music by
A. Composer</credit-words>
  </credit>
  <part-list><score-part id="P1"><part-name>Drums</part-name>
    <score-instrument id="P1-I1"><instrument-name>Snare</instrument-name>
    </score-instrument>
    <score-instrument id="P1-I2"><instrument-name>Kick</instrument-name>
    </score-instrument>
  </score-part></part-list>
  <part id="P1"><measure number="1">
    <attributes><divisions>1</divisions></attributes>
    <note><pitch><step>C</step><octave>5</octave></pitch><duration>2</duration>
      <instrument id="P1-I2"/><voice>1</voice><type>half</type></note>
    <note><pitch><step>E</step><octave>5</octave></pitch><duration>2</duration>
      <instrument id="P1-I1"/><voice>1</voice><type>half</type></note>
  </measure></part>
</score-partwise>''';
    final before = const MusicXmlReader().read(source);

    test('keeps the page it is to be laid out on', () {
      for (final score in [before, reopen(before).score]) {
        final defaults = score.defaults;
        final page = defaults.pageLayout;
        expect(
          [page.oddMarginLeft, page.oddMarginRight, page.oddMarginTop],
          [90, 60, 70],
        );
        expect(
          [page.evenMarginLeft, page.evenMarginRight, page.evenMarginBottom],
          [60, 90, 75],
        );
        expect(defaults.systemLayout.leftMargin, 20);
        expect(defaults.systemLayout.rightMargin, 5);
        expect(defaults.staffDistance, 85);
        expect(defaults.musicFont, 'Maestro,engraved');
        expect(defaults.wordFont, 'Times New Roman');
        expect(defaults.lyricFont, 'Book Antiqua');
      }
    });

    test('keeps the words printed on the page', () {
      for (final score in [before, reopen(before).score]) {
        expect(
          [for (final credit in score.credits) credit.text],
          ['Ave Maria', 'Words and Music by\nA. Composer'],
        );
      }
    });

    test('keeps which instrument plays each note', () {
      for (final score in [before, reopen(before).score]) {
        expect(
          [
            for (final chord in chordsOf(score))
              chord.notes.single.instrumentId,
          ],
          ['P1-I2', 'P1-I1'],
        );
      }
    });
  });

  test('a measure keeps how far apart its system and staves are set', () {
    // A page turn gives the distance of the new system from the top of the
    // page, and a system that needs more room says so.
    final before = read(
      '''
<measure number="1">
  <print><system-layout><top-system-distance>81</top-system-distance>
  </system-layout></print>${attributes()}${note('C', 5, 48, 'whole')}
</measure>
<measure number="2">
  <print new-system="yes" staff-spacing="95">
    <system-layout><system-distance>159</system-distance></system-layout>
  </print>${note('C', 5, 48, 'whole')}
</measure>''',
    ).score;
    for (final score in [before, reopen(before).score]) {
      final hints = [
        for (final measure in score.parts.single.measures) measure.printHint,
      ];
      expect(hints.first?.topSystemDistance, 81);
      expect(hints.last?.newSystem, isTrue);
      expect(hints.last?.systemDistance, 159);
      expect(hints.last?.staffSpacing, 95);
    }
  });

  test('a change of clef under a held note stays where it is', () {
    // The right hand holds a whole note while the left changes clef halfway
    // through the measure. The change belongs to no voice, and written after
    // the whole note it would be read at the end of the measure.
    const grandStaff = '''
<staves>2</staves>
<clef number="1"><sign>G</sign><line>2</line></clef>
<clef number="2"><sign>F</sign><line>4</line></clef>''';
    final before = read(
      '''
<measure number="1">${attributes(more: grandStaff)}
  ${note('G', 5, 48, 'whole', staff: 1)}
  <backup><duration>48</duration></backup>
  ${note('C', 3, 24, 'half', voice: 2, staff: 2)}
  <attributes><clef number="2"><sign>G</sign><line>2</line></clef></attributes>
  ${note('C', 5, 24, 'half', voice: 2, staff: 2)}
</measure>''',
    ).score;
    for (final score in [before, reopen(before).score]) {
      final measure = score.parts.single.measures.single;
      expect(
        [for (final change in measure.attributeChanges) change.position],
        [model.Fraction.zero, model.Fraction(1, 2)],
      );
      expect(
        [for (final chord in chordsOf(score)) '${chord.position}'],
        ['0', '0', '1/2'],
      );
    }
  });

  test('a direction keeps the details it is drawn with', () {
    final before = read(
      '''
<measure number="1">${attributes()}
  <direction placement="above"><direction-type>
    <rehearsal enclosure="circle">A</rehearsal>
  </direction-type></direction>
  <direction placement="above"><direction-type>
    <metronome><beat-unit>quarter</beat-unit><beat-unit-dot/>
      <beat-unit>half</beat-unit><beat-unit-dot/><beat-unit-dot/></metronome>
  </direction-type></direction>
  <direction placement="below"><direction-type>
    <pedal type="start" line="yes" sign="no"/>
  </direction-type></direction>
  ${note('C', 5, 48, 'whole')}
</measure>''',
    ).score;
    for (final score in [before, reopen(before).score]) {
      final types = [
        for (final direction
            in score.parts.single.measures.single.events
                .whereType<model.Direction>())
          ...direction.types,
      ];
      expect(
        types.whereType<model.RehearsalDirection>().single.enclosure,
        'circle',
      );
      final metronome = types.whereType<model.MetronomeDirection>().single;
      expect(metronome.beatUnitDots, 1);
      expect(metronome.secondBeatUnit, model.NoteType.half);
      expect(metronome.secondBeatUnitDots, 2);
      final pedal = types.whereType<model.PedalDirection>().single;
      expect(pedal.line, isTrue);
      expect(pedal.sign, isFalse);
    }
  });

  test('playback written under a held note is heard where it was', () {
    // The change of tempo comes halfway through the whole note. All that is
    // left of its direction to write is the sound, which has to say how far
    // back from the end of the note it belongs, as the direction did.
    final before = read(
      '''
<measure number="1">${attributes()}
  ${note('C', 5, 48, 'whole')}
  <direction><direction-type>
    <dashes type="stop" number="1"/>
  </direction-type><offset>-24</offset><sound tempo="96"/></direction>
</measure>''',
    ).score;
    for (final score in [before, reopen(before).score]) {
      final direction = score.parts.single.measures.single.events
          .whereType<model.Direction>()
          .single;
      expect(direction.position, model.Fraction(1, 2));
      expect(direction.sound?.tempo, 96);
    }
  });

  test('an instrument keeps how far from its notes it sounds', () {
    // As far down as written, also where the file gives the semitones alone
    // and leaves out how many letter names that is.
    for (final (diatonic, chromatic, octaves) in [
      (null, -2, null),
      (null, -7, null),
      (null, -12, null),
      (null, 12, null),
      (null, 3, null),
      (null, -2, -1),
      (-1, -2, null),
      (-5, -9, -1),
      (7, 12, null),
    ]) {
      final transpose = [
        if (diatonic != null) '<diatonic>$diatonic</diatonic>',
        '<chromatic>$chromatic</chromatic>',
        if (octaves != null) '<octave-change>$octaves</octave-change>',
      ].join();
      final before = read(
        '<measure number="1">'
        '${attributes(more: '<transpose>$transpose</transpose>')}'
        '${note('C', 5, 48, 'whole')}</measure>',
      ).score;
      model.Interval intervalOf(model.Score score) => score
          .parts
          .single
          .measures
          .single
          .attributes
          .transposes
          .values
          .single
          .interval;
      expect(
        intervalOf(before).chromaticSemitones,
        chromatic + 12 * (octaves ?? 0),
        reason: transpose,
      );
      expect(
        intervalOf(reopen(before).score),
        intervalOf(before),
        reason: transpose,
      );
    }
  });

  group('a size that is no number', () {
    test('is left out of what is read, and the score can be saved', () {
      final before = read('''
<measure number="1">${attributes()}
  <direction placement="above">
    <direction-type><words font-size="1e999">dolce</words></direction-type>
  </direction>
  <direction placement="above"><direction-type>
    <metronome><beat-unit>quarter</beat-unit><per-minute>1e999</per-minute>
    </metronome>
  </direction-type></direction>
  ${note('C', 5, 48, 'whole')}
</measure>''').score;
      for (final score in [before, reopen(before).score]) {
        final types = [
          for (final direction
              in score.parts.single.measures.single.events
                  .whereType<model.Direction>())
            ...direction.types,
        ];
        final words = types.whereType<model.WordsDirection>().single;
        expect((words.text, words.fontSize), ('dolce', null));
        final metronome = types.whereType<model.MetronomeDirection>().single;
        expect(metronome.perMinute, isNull);
      }
    });

    test('in a score made in code does not keep it from being saved', () {
      final measure = model.Measure(
        number: '1',
        events: [
          model.Direction(
            position: model.Fraction.zero,
            types: const [
              model.WordsDirection('dolce', fontSize: double.infinity),
              model.MetronomeDirection(
                beatUnit: model.NoteType.quarter,
                perMinute: double.nan,
              ),
            ],
          ),
          model.Rest.wholeMeasure(measureDuration: model.Fraction(1)),
        ],
      );
      final part = model.Part(id: 'P1', name: 'Flute')..measures.add(measure);
      final xml = const MusicXmlWriter().write(model.Score(parts: [part]));
      expect(xml, isNot(contains('font-size')));
      expect(xml, isNot(contains('NaN')));
      expect(xml, contains('dolce'));
    });
  });

  group('a metronome mark that gives no plain number', () {
    model.MetronomeDirection metronomeOf(model.Score score) => score
        .parts
        .single
        .measures
        .single
        .events
        .whereType<model.Direction>()
        .single
        .types
        .whereType<model.MetronomeDirection>()
        .single;

    model.Score marked(String perMinute) => read('''
<measure number="1">${attributes()}
  <direction placement="above"><direction-type>
    <metronome><beat-unit>quarter</beat-unit>
      <per-minute>$perMinute</per-minute></metronome>
  </direction-type></direction>
  ${note('C', 5, 48, 'whole')}
</measure>''').score;

    test('keeps what it says in place of one', () {
      for (final said in ['c. 120', '132-144', 'ca. 60 - 66']) {
        final before = marked(said);
        for (final score in [before, reopen(before).score]) {
          final metronome = metronomeOf(score);
          expect(metronome.perMinute, isNull);
          expect(metronome.perMinuteText, said);
        }
        expect(
          const MusicXmlWriter().write(before),
          contains('<per-minute>$said</per-minute>'),
        );
      }
    });

    test('has only the number where it gives one', () {
      final metronome = metronomeOf(marked(' 96 '));
      expect(metronome.perMinute, 96);
      expect(metronome.perMinuteText, isNull);
    });

    test('is written with all a file must say of one, '
        'though nothing stands right of its sign', () {
      // A mark of a note alone is not one the format knows: a program that
      // checks the file it is given turns it away.
      final measure = model.Measure(
        number: '1',
        events: [
          model.Direction(
            position: model.Fraction.zero,
            types: const [
              model.MetronomeDirection(beatUnit: model.NoteType.quarter),
            ],
          ),
          model.Rest.wholeMeasure(measureDuration: model.Fraction(1)),
        ],
      );
      final part = model.Part(id: 'P1', name: 'Flute')..measures.add(measure);
      final score = model.Score(parts: [part]);
      expect(
        const MusicXmlWriter().write(score),
        matches(RegExp(r'<per-minute\s*/>|<per-minute></per-minute>')),
      );
      final metronome = metronomeOf(reopen(score).score);
      expect(metronome.perMinute, isNull);
      expect(metronome.perMinuteText, isNull);
    });
  });

  test(
    'brackets that end on the same part are written alike at every save',
    () {
      // The reader kept them in the order they end in and the writer began
      // them in the order they were kept: the outer and the inner one changed
      // places in the file at every save.
      const part = '''
<measure number="1"><attributes><divisions>1</divisions></attributes>
  <note><rest measure="yes"/><duration>4</duration><voice>1</voice></note>
</measure>''';
      final score = const MusicXmlReader().read('''
<score-partwise version="4.0">
  <part-list>
    <part-group number="1" type="start">
      <group-symbol>bracket</group-symbol></part-group>
    <part-group number="2" type="start">
      <group-symbol>brace</group-symbol></part-group>
    <score-part id="P1"><part-name>Violin I</part-name></score-part>
    <score-part id="P2"><part-name>Violin II</part-name></score-part>
    <part-group number="2" type="stop"/>
    <part-group number="1" type="stop"/>
    <score-part id="P3"><part-name>Viola</part-name></score-part>
  </part-list>
  <part id="P1">$part</part><part id="P2">$part</part><part id="P3">$part</part>
</score-partwise>''');
      // Outermost first, as the score says they are kept.
      expect(
        [for (final group in score.partGroups) (group.number, group.symbol)],
        [('1', model.GroupSymbol.bracket), ('2', model.GroupSymbol.brace)],
      );
      final once = const MusicXmlWriter().write(score);
      final twice = const MusicXmlWriter().write(
        const MusicXmlReader().read(once),
      );
      expect(twice, once);
      expect(
        RegExp(
          '<part-group type="(start|stop)" number="(.)"',
        ).allMatches(once).map((match) => '${match[1]} ${match[2]}'),
        ['start 1', 'start 2', 'stop 2', 'stop 1'],
      );
    },
  );
}
