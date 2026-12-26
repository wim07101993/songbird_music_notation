import 'package:songbird_musicxml/songbird_musicxml.dart';
import 'package:songbird_score/songbird_score.dart' as model;
import 'package:test/test.dart';

/// What a file writes in one place and means in another: the chords after a
/// rest that belong over it, and the ties that end in another voice.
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

  const attributes = '''
<attributes><divisions>4</divisions>
  <time><beats>4</beats><beat-type>4</beat-type></time>
  <clef><sign>G</sign><line>2</line></clef>
</attributes>''';

  String note(String step, int octave, int duration, int voice, String tie) =>
      '<note><pitch><step>$step</step><octave>$octave</octave></pitch>'
      '<duration>$duration</duration>'
      '${tie.isEmpty ? '' : '<tie type="$tie"/>'}'
      '<voice>$voice</voice>'
      '${tie.isEmpty ? '' : '<notations><tied type="$tie"/></notations>'}'
      '</note>';

  group('the chords over a measure of rest', () {
    String harmony(String step, String offset) =>
        '<harmony><root><root-step>$step</root-step></root>'
        '<kind>major</kind>$offset</harmony>';
    final source =
        '<measure number="1">$attributes${harmony('C', '')}'
        '<note><rest measure="yes"/><duration>16</duration><voice>1</voice></note>'
        '${harmony('F', '<offset>-8</offset>')}'
        '${harmony('G', '<offset>-4</offset>')}</measure>';

    List<model.Fraction> positionsIn(model.Score score) => [
      for (final harmony
          in score.parts.single.measures.single.events
              .whereType<model.Harmony>())
        harmony.position,
    ]..sort();

    final expected = [
      model.Fraction.zero,
      model.Fraction(1, 2),
      model.Fraction(3, 4),
    ];

    test('stand where their offset puts them', () {
      expect(positionsIn(read(source).score), expected);
    });

    test('still do after being written back out', () {
      final xml = const MusicXmlWriter().write(read(source).score);
      expect(positionsIn(const MusicXmlReader().read(xml)), expected);
    });
  });

  test('a mark over the middle of a note keeps its place in a file', () {
    final result = read(
      '<measure number="1">$attributes${note('C', 5, 16, 1, '')}'
      '<direction><direction-type><dynamics><p/></dynamics></direction-type>'
      '<offset>-8</offset></direction></measure>',
    );
    final again = const MusicXmlReader().read(
      const MusicXmlWriter().write(result.score),
    );
    final direction = again.parts.single.measures.single.events
        .whereType<model.Direction>()
        .single;
    expect(direction.position, model.Fraction(1, 2));
  });

  test('a tie goes on in the voice that takes the note over', () {
    // The D of the first measure is held on by the second voice of the next,
    // and the first voice ties a D of its own a measure later. Matched within
    // a voice, the first D was tied to the last across everything between.
    final result = read(
      '<measure number="1">$attributes'
      '${note('D', 4, 16, 1, 'start')}</measure>'
      '<measure number="2">${note('G', 4, 16, 1, '')}'
      '<backup><duration>16</duration></backup>'
      '${note('D', 4, 8, 2, 'stop')}${note('D', 4, 8, 2, 'start')}</measure>'
      '<measure number="3">${note('D', 4, 16, 1, 'stop')}</measure>',
    );
    expect(result.warnings, isEmpty);
    final ties = result.score.parts.single.spanners
        .whereType<model.Tie>()
        .toList();
    expect(
      [for (final tie in ties) (tie.start.voice, tie.end.voice)],
      [(1, 2), (2, 1)],
    );
  });

  test('a tie may end in a voice read before the one it starts in', () {
    final result = read(
      '<measure number="1">$attributes'
      '<note><rest/><duration>8</duration><voice>1</voice></note>'
      '${note('E', 4, 8, 1, 'stop')}'
      '<backup><duration>16</duration></backup>'
      '${note('E', 4, 8, 2, 'start')}</measure>',
    );
    expect(result.warnings, isEmpty);
    final tie = result.score.parts.single.spanners
        .whereType<model.Tie>()
        .single;
    expect((tie.start.voice, tie.end.voice), (2, 1));
  });

  /// Each tie of [score] as the measure, place and voice of its two ends.
  List<String> tiesOf(model.Score score) {
    final part = score.parts.single;
    String where(model.MusicalEvent event) {
      final measure = part.measures.indexWhere(
        (measure) => measure.events.contains(event),
      );
      return '${measure + 1}@${event.position} v${event.voice}';
    }

    return [
      for (final tie in part.spanners.whereType<model.Tie>())
        '${where(tie.start)} to ${where(tie.end)}',
    ]..sort();
  }

  test('a tie another voice takes over outlasts a new one in its own', () {
    // The D of the first measure is held on by the second voice of the next,
    // while the first voice strikes a D of its own later in that measure and
    // ties it over the barline. The first voice is read first: its new tie
    // used to throw out the one still waiting for the second voice.
    final result = read(
      '<measure number="1">$attributes'
      '${note('D', 4, 16, 1, 'start')}</measure>'
      '<measure number="2">${note('G', 4, 8, 1, '')}'
      '${note('D', 4, 8, 1, 'start')}'
      '<backup><duration>16</duration></backup>'
      '${note('D', 4, 8, 2, 'stop')}${note('B', 3, 8, 2, '')}</measure>'
      '<measure number="3">${note('D', 4, 16, 1, 'stop')}</measure>',
    );
    expect(result.warnings, isEmpty);
    expect(tiesOf(result.score), ['1@0 v1 to 2@0 v2', '2@1/2 v1 to 3@0 v1']);
  });

  test('a tie its voice has left behind is not ended by a later note', () {
    // The first D is tied to nothing. The voice goes on, ties a second D
    // over the barline, and two measures later ends a tie that never began.
    // That end is a loose one too: the voice gave the first tie up when it
    // began another on the same note.
    final result = read('''
<measure number="1">$attributes
  ${note('D', 4, 4, 1, 'start')}${note('G', 4, 4, 1, '')}
  ${note('D', 4, 8, 1, 'start')}</measure>
<measure number="2">${note('D', 4, 16, 1, 'stop')}</measure>
<measure number="3">${note('G', 4, 16, 1, '')}</measure>
<measure number="4">${note('D', 4, 16, 1, 'stop')}</measure>''');
    expect(tiesOf(result.score), ['1@1/2 v1 to 2@0 v1']);
    expect(result.warnings, [
      'a tie ends on D4 without starting',
      'a tie starts on D4 but never ends',
    ]);
  });

  test('a tie is not carried over a rest into another voice', () {
    // A quarter note left ringing in the second voice, three beats of rest,
    // and in the next measure the first voice ends a tie nobody began. They
    // are two loose ends, and joined they were a tie drawn across the rest.
    final result = read(
      '<measure number="1">$attributes${note('C', 5, 16, 1, '')}'
      '<backup><duration>16</duration></backup>'
      '${note('E', 4, 4, 2, 'start')}'
      '<note><rest/><duration>12</duration><voice>2</voice></note></measure>'
      '<measure number="2">${note('E', 4, 16, 1, 'stop')}</measure>',
    );
    expect(tiesOf(result.score), isEmpty);
    expect(result.warnings, [
      'a tie ends on E4 without starting',
      'a tie starts on E4 but never ends',
    ]);
  });

  test('a tie over the barline still goes on in another voice', () {
    final result = read(
      '<measure number="1">$attributes${note('C', 5, 16, 1, '')}'
      '<backup><duration>16</duration></backup>'
      '<note><rest/><duration>12</duration><voice>2</voice></note>'
      '${note('E', 4, 4, 2, 'start')}</measure>'
      '<measure number="2">${note('E', 4, 16, 1, 'stop')}</measure>',
    );
    expect(result.warnings, isEmpty);
    expect(tiesOf(result.score), ['1@3/4 v2 to 2@0 v1']);
  });

  group('a tie nothing ends', () {
    // A note left to ring, or tied into a second ending: the second C both
    // ends the tie from the first and begins one that goes nowhere.
    final source =
        '''
<measure number="1">$attributes${note('C', 4, 8, 1, 'start')}
  <note><pitch><step>C</step><octave>4</octave></pitch><duration>8</duration>
    <tie type="stop"/><tie type="start"/><voice>1</voice>
    <notations><tied type="stop"/><tied type="start"/></notations></note>
</measure>''';

    List<String> tieStatesOf(model.Score score) => [
      for (final chord
          in score.parts.single.measures.single.eventsInOrder
              .whereType<model.Chord>())
        '${chord.notes.single.tie.name} ${chord.notes.single.tied}',
    ];

    test('is reported, and the note keeps what the file said of it', () {
      final result = read(source);
      expect(result.warnings, ['a tie starts on C4 but never ends']);
      expect(tieStatesOf(result.score), ['start true', 'stopStart true']);
      expect(tiesOf(result.score), ['1@0 v1 to 1@1/2 v1']);
    });

    test('is still there after being written back out', () {
      final xml = const MusicXmlWriter().write(read(source).score);
      expect('<tied type="start"'.allMatches(xml), hasLength(2));
      final again = const MusicXmlReader().read(xml);
      expect(tieStatesOf(again), ['start true', 'stopStart true']);
      expect(tiesOf(again), ['1@0 v1 to 1@1/2 v1']);
    });
  });

  group('a tie between notes without a pitch', () {
    // A roll held over the barline on a drum: the notes say where on the
    // staff they are written and nothing about how high they sound.
    String struck(String tie) =>
        '''
<note>
  <unpitched><display-step>C</display-step><display-octave>5</display-octave>
  </unpitched>
  <duration>16</duration><tie type="$tie"/><voice>1</voice>
  <notations><tied type="$tie"/></notations>
</note>''';
    final source =
        '''
<measure number="1">$attributes${struck('start')}</measure>
<measure number="2">${struck('stop')}</measure>''';

    test('is read as a tie', () {
      final result = read(source);
      expect(result.warnings, isEmpty);
      expect(tiesOf(result.score), ['1@0 v1 to 2@0 v1']);
      expect(
        [
          for (final chord in result.score.parts.single.chords)
            chord.notes.single.tied,
        ],
        [true, true],
      );
    });

    test('is still drawn after being written back out', () {
      final xml = const MusicXmlWriter().write(read(source).score);
      expect('<tied'.allMatches(xml), hasLength(2));
      expect(tiesOf(const MusicXmlReader().read(xml)), ['1@0 v1 to 2@0 v1']);
    });

    test('is reported when it ends without having begun', () {
      final result = read(
        '<measure number="1">$attributes${struck('stop')}</measure>',
      );
      expect(result.warnings, ['a tie ends on C5 without starting']);
    });
  });
}
