import 'package:songbird_musicxml/songbird_musicxml.dart';
import 'package:songbird_score/songbird_score.dart' as model;
import 'package:test/test.dart';

/// What a file says somewhere other than the usual place: a tuplet that
/// begins on a rest, a slur hung on the second note of a chord, a key change
/// in an `<attributes>` block of its own, a stem that is stated as absent.
///
/// Each is valid, each is written by programs people use, and each was passed
/// over because the reader looked for it only where it usually is.
void main() {
  MusicXmlReadResult read(String measures, {bool deriveStems = true}) =>
      MusicXmlReader(deriveStemDirections: deriveStems).readDocument(
        MusicXmlDocument.parse('''
<score-partwise version="4.0">
  <part-list><score-part id="P1"><part-name>Piano</part-name></score-part></part-list>
  <part id="P1">$measures</part>
</score-partwise>
'''),
      );

  model.Score reopen(model.Score score) =>
      const MusicXmlReader().read(const MusicXmlWriter().write(score));

  const attributes = '''
<attributes><divisions>12</divisions>
  <time><beats>4</beats><beat-type>4</beat-type></time>
  <clef><sign>G</sign><line>2</line></clef>
</attributes>''';

  String note(
    String step,
    int octave,
    int duration,
    String type, {
    bool chord = false,
    int voice = 1,
    String stem = '',
    String after = '',
    String notations = '',
  }) =>
      '<note>${chord ? '<chord/>' : ''}'
      '<pitch><step>$step</step><octave>$octave</octave></pitch>'
      '<duration>$duration</duration><voice>$voice</voice>'
      '<type>$type</type>$after'
      '${stem.isEmpty ? '' : '<stem>$stem</stem>'}'
      '${notations.isEmpty ? '' : '<notations>$notations</notations>'}'
      '</note>';

  List<model.Chord> chordsOf(model.Score score) => [
    for (final measure in score.parts.single.measures)
      ...measure.eventsInOrder.whereType<model.Chord>(),
  ];

  group('a tuplet that begins or ends on a rest', () {
    const triplet =
        '<time-modification><actual-notes>3</actual-notes>'
        '<normal-notes>2</normal-notes></time-modification>';
    String rest(String notations) =>
        '<note><rest/><duration>4</duration><voice>1</voice>'
        '<type>eighth</type>$triplet'
        '<notations>$notations</notations></note>';
    final source =
        '<measure number="1">$attributes'
        '${rest('<tuplet type="start" bracket="yes"/>')}'
        '${note('E', 4, 4, 'eighth', after: triplet)}'
        '${note('G', 4, 4, 'eighth', after: triplet, notations: '<tuplet type="stop"/>')}'
        '${note('E', 4, 4, 'eighth', after: triplet, notations: '<tuplet type="start"/>')}'
        '${note('G', 4, 4, 'eighth', after: triplet)}'
        '${rest('<tuplet type="stop"/>')}'
        '${note('C', 5, 24, 'half')}</measure>';

    /// Each tuplet of [score] as what it runs between and how it is drawn.
    List<String> tupletsOf(model.Score score) => [
      for (final tuplet
          in score.parts.single.spanners.whereType<model.Tuplet>())
        [
          '${tuplet.start.runtimeType}@${tuplet.start.position}',
          'to',
          '${tuplet.end.runtimeType}@${tuplet.end.position}',
          '${tuplet.actualNotes}:${tuplet.normalNotes}',
          tuplet.bracket,
        ].join(' '),
    ];

    test('is read, with its ends on the rests', () {
      final result = read(source);
      expect(result.warnings, isEmpty);
      expect(tupletsOf(result.score), [
        'Rest@0 to Chord@1/6 3:2 true',
        'Chord@1/4 to Rest@5/12 3:2 null',
      ]);
    });

    test('is still there after being written back out', () {
      final score = read(source).score;
      expect(tupletsOf(reopen(score)), tupletsOf(score));
    });
  });

  group('a note of a chord other than the first', () {
    // The marks hang on the E, which the file writes as the second note of
    // the chord.
    const marks = '''
<slur type="start" number="1"/>
<articulations><staccato/></articulations>
<ornaments><trill-mark/></ornaments>
<fermata type="upright"/>''';
    final source =
        '<measure number="1">$attributes'
        '${note('C', 4, 24, 'half')}'
        '${note('E', 4, 24, 'half', chord: true, notations: marks)}'
        '${note('D', 4, 24, 'half', notations: '<slur type="stop" number="1"/>')}'
        '</measure>';

    test('may carry what is said of the whole chord', () {
      final result = read(source);
      expect(result.warnings, isEmpty);
      final chords = chordsOf(result.score);
      expect(chords.first.articulations, [model.Articulation.staccato]);
      expect(chords.first.ornaments, [model.Ornament.trillMark]);
      expect(chords.first.fermatas, hasLength(1));
      final slur = result.score.parts.single.spanners
          .whereType<model.Slur>()
          .single;
      expect(identical(slur.start, chords.first), isTrue);
      expect(identical(slur.end, chords.last), isTrue);
    });

    test('does not say again what the chord has been told', () {
      // Some programs repeat a chord's marks on each of its notes.
      const marks = '''
<articulations><accent/></articulations>
<ornaments><tremolo type="single">3</tremolo></ornaments>
<fermata type="upright"/><arpeggiate/>''';
      final chord = chordsOf(
        read(
          '<measure number="1">$attributes'
          '${note('C', 4, 48, 'whole', notations: marks)}'
          '${note('E', 4, 48, 'whole', chord: true, notations: marks)}'
          '${note('G', 4, 48, 'whole', chord: true, notations: marks)}'
          '</measure>',
        ).score,
      ).single;
      expect(chord.articulations, [model.Articulation.accent]);
      expect(chord.ornaments, [model.Ornament.tremolo]);
      expect(chord.fermatas, hasLength(1));
      expect(chord.arpeggiate, isTrue);
    });
  });

  group('a second block of attributes at the start of a measure', () {
    // The key in one block and the metre in the next, as a program writes
    // them that keeps each change to itself.
    final source =
        '''
<measure number="1">$attributes${note('C', 5, 48, 'whole')}</measure>
<measure number="2">
  <attributes><key><fifths>2</fifths></key></attributes>
  <attributes>
    <time><beats>3</beats><beat-type>4</beat-type></time>
    <measure-style><multiple-rest>3</multiple-rest></measure-style>
  </attributes>
  ${note('C', 5, 36, 'half', after: '<dot/>')}
</measure>''';

    test('is part of what the measure opens with', () {
      final measure = read(source).score.parts.single.measures[1];
      // What is drawn at the head of a measure is what it opens with.
      final opening = measure.attributesOrNull!;
      expect(opening.keys[model.allStaves]?.fifths, 2);
      expect(opening.time?.measureDuration, model.Fraction(3, 4));
      expect(opening.measureStyles.single.multipleRest, 3);
      expect(measure.attributeChanges, hasLength(1));
    });

    test('is still part of it after being written back out', () {
      final opening = reopen(
        read(source).score,
      ).parts.single.measures[1].attributesOrNull!;
      expect(opening.keys[model.allStaves]?.fifths, 2);
      expect(opening.time?.measureDuration, model.Fraction(3, 4));
      expect(opening.measureStyles.single.multipleRest, 3);
    });

    test('does not swallow a change later in the measure', () {
      final measure = read(
        '<measure number="1">$attributes${note('C', 5, 24, 'half')}'
        '<attributes><clef><sign>F</sign><line>4</line></clef></attributes>'
        '${note('C', 3, 24, 'half')}</measure>',
      ).score.parts.single.measures.single;
      expect(
        [for (final change in measure.attributeChanges) change.position],
        [model.Fraction.zero, model.Fraction(1, 2)],
      );
      expect(measure.attributesOrNull!.clefs[1], model.Clef.treble);
    });
  });

  group('a note written without a stem', () {
    final source =
        '<measure number="1">$attributes'
        '${note('B', 4, 12, 'quarter', stem: 'none')}'
        '${note('B', 4, 12, 'quarter', stem: 'up')}'
        '${note('B', 4, 12, 'quarter')}'
        '${note('B', 4, 12, 'quarter', stem: 'none')}</measure>';

    test('is read as one that is not to have a stem drawn', () {
      final chords = chordsOf(read(source).score);
      expect(
        [for (final chord in chords) chord.printStem],
        [false, true, true, false],
      );
    });

    test('is written back out without one', () {
      final xml = const MusicXmlWriter().write(read(source).score);
      expect('<stem>none</stem>'.allMatches(xml), hasLength(2));
      expect(
        [
          for (final chord in chordsOf(reopen(read(source).score)))
            chord.printStem,
        ],
        [false, true, true, false],
      );
    });

    test('stays without one when the stems are not worked out', () {
      final chords = chordsOf(read(source, deriveStems: false).score);
      expect(chords.first.printStem, isFalse);
      expect(chords[2].stem, model.StemDirection.none);
      expect(chords[2].printStem, isTrue);
    });
  });

  group('a stem the file states', () {
    List<String> stemsOf(model.Score score) => [
      for (final chord in chordsOf(score))
        'v${chord.voice} ${chord.notes.single.pitch} ${chord.stem.name}',
    ];

    test('stands when a note beside it leaves its own unsaid', () {
      // A whole note has no stem to state, and used to be taken for a sign
      // that the file left all its stems to the reader.
      final score = read(
        '<measure number="1">$attributes'
        '${note('C', 5, 24, 'half')}'
        '${note('D', 5, 24, 'half', stem: 'up')}</measure>',
      ).score;
      expect(stemsOf(score), ['v1 C5 down', 'v1 D5 up']);
    });

    test('stands in a voice that shares its staff', () {
      // The lower line is the file's first voice, stems down as written,
      // under a second voice that states nothing.
      final score = read(
        '<measure number="1">$attributes'
        '${[for (var i = 0; i < 4; i++) note('E', 4, 12, 'quarter', stem: 'down')].join()}'
        '<backup><duration>48</duration></backup>'
        '${note('G', 5, 24, 'half', voice: 2)}'
        '${note('G', 5, 24, 'half', voice: 2)}</measure>',
      ).score;
      expect(
        stemsOf(score).where((line) => line.startsWith('v1')),
        everyElement('v1 E4 down'),
      );
    });
  });

  group('a whole rest that lasts as long as its measure', () {
    // How a rest that fills the measure was written before a file could say
    // so outright, and by many programs still is: a whole rest whatever the
    // metre, with the length of the measure for its duration.
    const source = '''
<measure number="1">
  <attributes><divisions>12</divisions>
    <time><beats>3</beats><beat-type>8</beat-type></time>
    <clef><sign>G</sign><line>2</line></clef>
  </attributes>
  <note><rest/><duration>18</duration><voice>1</voice><type>whole</type></note>
  <backup><duration>18</duration></backup>
  <note><pitch><step>D</step><octave>4</octave></pitch><duration>12</duration>
    <voice>2</voice><type>quarter</type></note>
  <note><pitch><step>G</step><octave>4</octave></pitch><duration>6</duration>
    <voice>2</voice><type>eighth</type></note>
</measure>''';

    /// The measure of [score] as where each thing in it is and how long it
    /// lasts.
    List<String> timingOf(model.Score score) => [
      for (final event in score.parts.single.measures.single.eventsInOrder)
        [
          'voice ${event.voice}',
          if (event is model.Rest && event.isMeasureRest) 'measure rest',
          'at ${event.position} for ${event.duration}',
        ].join(' '),
    ];

    test('is the rest of the measure, and no longer than it', () {
      final result = read(source);
      expect(result.warnings, isEmpty);
      // Read as a whole note long, it pushed the voice written after it past
      // the end of the measure.
      expect(timingOf(result.score), [
        'voice 1 measure rest at 0 for 3/8',
        'voice 2 at 0 for 1/4',
        'voice 2 at 1/4 for 1/8',
      ]);
    });

    test('is still that after being written back out', () {
      final score = read(source).score;
      expect(timingOf(reopen(score)), timingOf(score));
    });

    test('is not one that lasts a whole note in a longer measure', () {
      final rest =
          read('''
<measure number="1">
  <attributes><divisions>1</divisions>
    <time><beats>4</beats><beat-type>2</beat-type></time>
  </attributes>
  <note><rest/><duration>4</duration><voice>1</voice><type>whole</type></note>
  <note><pitch><step>D</step><octave>4</octave></pitch><duration>4</duration>
    <voice>1</voice><type>whole</type></note>
</measure>''').score.parts.single.measures.single.events.first
              as model.Rest;
      expect(rest.isMeasureRest, isFalse);
      expect(rest.duration, model.Fraction(1));
    });
  });
}
