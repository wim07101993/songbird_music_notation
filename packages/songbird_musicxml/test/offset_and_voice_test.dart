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
}
