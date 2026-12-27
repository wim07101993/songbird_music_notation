import 'package:songbird_musicxml/songbird_musicxml.dart';
import 'package:songbird_score/songbird_score.dart' as model;
import 'package:test/test.dart';

/// What a file prints on its pages around the music: the title, the
/// composer, the page numbers.
///
/// Each is a credit, and a credit says more than its words: the page it is
/// on, what it is, and where on the page it stands. A program that opens the
/// file builds its title from that. Given the words alone it takes every one
/// of them for a credit it cannot place, and shows no title at all.
void main() {
  model.Score read(String header) => const MusicXmlReader().read('''
<score-partwise version="4.0">
  <movement-title>West Point</movement-title>
  $header
  <part-list><score-part id="P1"><part-name>Piano</part-name></score-part></part-list>
  <part id="P1"><measure number="1">
    <attributes><divisions>1</divisions><staves>2</staves></attributes>
    <note><pitch><step>C</step><octave>5</octave></pitch><duration>4</duration>
      <voice>1</voice><type>whole</type></note>
  </measure></part>
</score-partwise>''');

  model.Score reopened(model.Score score) =>
      const MusicXmlReader().read(const MusicXmlWriter().write(score));

  group('a credit', () {
    final before = read('''
<credit page="1">
  <credit-type>title</credit-type>
  <credit-words default-x="632" default-y="1458" font-size="24"
    font-weight="bold" justify="center" valign="top">West Point</credit-words>
</credit>
<credit page="1">
  <credit-type>composer</credit-type>
  <credit-words default-x="1124" default-y="1393" font-size="12"
    font-family="Times New Roman" font-style="italic" halign="right"
    justify="right" valign="top">Words and Music by
Jonatha Brooke</credit-words>
</credit>
<credit page="2">
  <credit-type>page number</credit-type>
  <credit-words default-x="632" default-y="1560" font-size="10"
    halign="center" valign="top">- 2 -</credit-words>
</credit>''');

    test('keeps the page it is on and what it is', () {
      for (final score in [before, reopened(before)]) {
        expect(
          [
            for (final credit in score.credits)
              (
                credit.text.split('\n').first,
                credit.page,
                credit.types.join(' and '),
              ),
          ],
          [
            ('West Point', 1, 'title'),
            ('Words and Music by', 1, 'composer'),
            ('- 2 -', 2, 'page number'),
          ],
        );
      }
    });

    test('keeps where on the page it stands and how it is set', () {
      for (final score in [before, reopened(before)]) {
        final title = score.credits.first.words.single;
        expect((title.defaultX, title.defaultY), (632, 1458));
        expect(
          (title.justify, title.halign, title.valign),
          (
            'center',
            null,
            'top',
          ),
        );
        expect((title.fontSize, title.fontWeight), (24, 'bold'));

        final composer = score.credits[1].words.single;
        expect((composer.justify, composer.halign), ('right', 'right'));
        expect(
          (composer.fontFamily, composer.fontStyle),
          (
            'Times New Roman',
            'italic',
          ),
        );
      }
    });

    test('is written as the file wrote it', () {
      final xml = const MusicXmlWriter().write(before);
      expect(xml, contains('<credit page="2">'));
      expect(xml, contains('<credit-type>page number</credit-type>'));
      expect(
        RegExp('<credit-words[^>]*>West Point').firstMatch(xml)?.group(0),
        allOf(
          contains('default-x="632"'),
          contains('default-y="1458"'),
          contains('justify="center"'),
          contains('valign="top"'),
          contains('font-size="24"'),
          contains('font-weight="bold"'),
        ),
      );
    });
  });

  test('a credit of several lines of words keeps each of them', () {
    final before = read('''
<credit page="1">
  <credit-words font-size="18" default-x="600" default-y="1500">Sonata</credit-words>
  <credit-words font-size="10" default-x="600" default-y="1460">for two pianos</credit-words>
</credit>''');
    for (final score in [before, reopened(before)]) {
      final credit = score.credits.single;
      expect(credit.page, 1);
      expect(
        [for (final words in credit.words) (words.text, words.fontSize)],
        [('Sonata', 18), ('for two pianos', 10)],
      );
      expect(credit.text, 'Sonatafor two pianos');
    }
  });

  test('a credit built from words alone is written on the first page', () {
    final score = read('')..credits.add(model.Credit.ofText('Andante'));
    expect(score.credits.single.page, 1);
    expect(reopened(score).credits.single.text, 'Andante');
  });

  group('the distance between the staves of a part', () {
    test('is kept for the staff it is said of', () {
      final before = read('''
<defaults>
  <staff-layout number="2"><staff-distance>65</staff-distance></staff-layout>
</defaults>''');
      for (final score in [before, reopened(before)]) {
        expect(score.defaults.staffDistance, isNull);
        expect(score.defaults.staffDistanceByStaff, {2: 65});
      }
      expect(
        const MusicXmlWriter().write(before),
        contains('<staff-layout number="2">'),
      );
    });

    test('is kept for each staff where two are said', () {
      final before = read('''
<defaults>
  <staff-layout number="1"><staff-distance>120</staff-distance></staff-layout>
  <staff-layout number="2"><staff-distance>65</staff-distance></staff-layout>
</defaults>''');
      for (final score in [before, reopened(before)]) {
        expect(score.defaults.staffDistanceByStaff, {1: 120, 2: 65});
      }
    });
  });
}
