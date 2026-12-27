import 'package:songbird_musicxml/songbird_musicxml.dart';
import 'package:songbird_score/songbird_score.dart' as model;
import 'package:test/test.dart';

/// Notes held over a barline, and what is printed in front of the notes of
/// the measure they are held into.
///
/// A tie into the next measure need not stay in its voice: the notes of an
/// arpeggio are each held on into a chord that another voice writes there.
/// And a note that is held on prints no accidental, where one that only says
/// it ends a tie, with no tie to end, is a note like any other.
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
<attributes><divisions>2</divisions>
  <key><fifths>0</fifths></key>
  <time><beats>4</beats><beat-type>4</beat-type></time>
  <clef><sign>G</sign><line>2</line></clef>
</attributes>''';

  String note(
    String step,
    int octave,
    int duration,
    String type, {
    int alter = 0,
    int voice = 1,
    bool chord = false,
    List<String> ties = const [],
    String accidental = '',
  }) =>
      '<note>${chord ? '<chord/>' : ''}'
      '<pitch><step>$step</step>'
      '${alter == 0 ? '' : '<alter>$alter</alter>'}'
      '<octave>$octave</octave></pitch>'
      '<duration>$duration</duration>'
      '${[for (final tie in ties) '<tie type="$tie"/>'].join()}'
      '<voice>$voice</voice><type>$type</type>'
      '${accidental.isEmpty ? '' : '<accidental>$accidental</accidental>'}'
      '${ties.isEmpty ? '' : '<notations>'
                '${[for (final tie in ties) '<tied type="$tie"/>'].join()}'
                '</notations>'}'
      '</note>';

  /// The accidental printed in front of each note of measure [number], low
  /// note first within a chord.
  List<String> accidentalsOf(model.Score score, {required int measure}) => [
    for (final chord
        in score.parts.single.measures[measure - 1].eventsInOrder
            .whereType<model.Chord>())
      for (final note in chord.sortedNotes)
        '${note.pitch} ${note.accidental?.type.name ?? 'none'}',
  ];

  group('an arpeggio of which every note is held into the next measure', () {
    // Half a measure of rest, then C sharp, E, G sharp and B as eighths, each
    // tied on. The next measure holds them as one chord under a whole note of
    // another voice, which makes the chord the second voice there.
    final source =
        '<measure number="1">$attributes'
        '<note><rest/><duration>4</duration><voice>1</voice>'
        '<type>half</type></note>'
        '${note('C', 4, 1, 'eighth', alter: 1, ties: ['start'], accidental: 'sharp')}'
        '${note('E', 4, 1, 'eighth', ties: ['start'])}'
        '${note('G', 4, 1, 'eighth', alter: 1, ties: ['start'], accidental: 'sharp')}'
        '${note('B', 4, 1, 'eighth', ties: ['start'])}'
        '</measure><measure number="2">'
        '${note('E', 5, 8, 'whole')}<backup><duration>8</duration></backup>'
        '${note('C', 4, 8, 'whole', alter: 1, voice: 2, ties: ['stop'])}'
        '${note('E', 4, 8, 'whole', voice: 2, chord: true, ties: ['stop'])}'
        '${note('G', 4, 8, 'whole', alter: 1, voice: 2, chord: true, ties: ['stop'])}'
        '${note('B', 4, 8, 'whole', voice: 2, chord: true, ties: ['stop'])}'
        '</measure>';

    test('has all four ties, though other notes follow each tied one', () {
      final result = read(source);
      expect(result.warnings, isEmpty);
      expect(
        result.score.parts.single.spanners.whereType<model.Tie>(),
        hasLength(4),
      );
    });

    test('prints nothing in front of the notes of the chord', () {
      expect(accidentalsOf(read(source).score, measure: 2), [
        'E5 none',
        'C#4 none',
        'E4 none',
        'G#4 none',
        'B4 none',
      ]);
    });

    test('still has four ties drawn into the chord after a save', () {
      final xml = const MusicXmlWriter().write(read(source).score);
      expect('<tied type="stop"'.allMatches(xml), hasLength(4));
    });
  });

  group('a note that says it ends a tie which no note began', () {
    // A first ending and a second: the F sharp of the first measure is tied
    // into the first ending, and the second ending opens with an F sharp
    // that says it is tied from before as well. Read straight through, as a
    // file is, nothing is left to tie it to.
    String endings(List<String> tiesOfSecondEnding) {
      final first = note(
        'F',
        4,
        8,
        'whole',
        alter: 1,
        ties: ['start'],
        accidental: 'sharp',
      );
      final firstEnding = note('F', 4, 8, 'whole', alter: 1, ties: ['stop']);
      final secondEnding = note(
        'F',
        4,
        8,
        'whole',
        alter: 1,
        ties: tiesOfSecondEnding,
      );
      final last = note(
        'F',
        4,
        8,
        'whole',
        alter: 1,
        ties: [if (tiesOfSecondEnding.contains('start')) 'stop'],
      );
      return '''
<measure number="1">$attributes$first</measure>
<measure number="2">
  <barline location="left"><ending number="1" type="start"/></barline>
  $firstEnding
  <barline location="right"><ending number="1" type="stop"/>
    <repeat direction="backward"/></barline>
</measure>
<measure number="3">
  <barline location="left"><ending number="2" type="start"/></barline>
  $secondEnding
</measure>
<measure number="4">$last</measure>''';
    }

    test('is printed with its sharp', () {
      final result = read(endings(['stop']));
      expect(accidentalsOf(result.score, measure: 3), ['F#4 sharp']);
    });

    test('is printed with its sharp when it is tied on as well', () {
      final result = read(endings(['stop', 'start']));
      expect(accidentalsOf(result.score, measure: 3), ['F#4 sharp']);
      // The note it is tied on to is held, and prints nothing.
      expect(accidentalsOf(result.score, measure: 4), ['F#4 none']);
    });

    test('still has the end of its tie drawn after a save', () {
      final source = endings(['stop']);
      expect('<tied type="stop"'.allMatches(source), hasLength(2));
      final xml = const MusicXmlWriter().write(read(source).score);
      expect('<tied type="stop"'.allMatches(xml), hasLength(2));
    });
  });

  test('a pitch held over the barline is given its accidental when it is '
      'struck again in that measure', () {
    // F sharp held into the next measure for a quarter, then struck again.
    // The held note prints nothing, so nothing in the measure has said that
    // the F is sharp: the struck one has to.
    final result = read(
      '<measure number="1">$attributes'
      '${note('F', 4, 8, 'whole', alter: 1, ties: ['start'])}</measure>'
      '<measure number="2">'
      '${note('F', 4, 2, 'quarter', alter: 1, ties: ['stop'])}'
      '${note('F', 4, 6, 'half', alter: 1)}</measure>',
    );
    expect(accidentalsOf(result.score, measure: 2), [
      'F#4 none',
      'F#4 sharp',
    ]);
  });
}
