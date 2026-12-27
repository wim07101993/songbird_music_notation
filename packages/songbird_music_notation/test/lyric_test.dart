import 'package:flutter_test/flutter_test.dart';
import 'package:songbird_music_notation/songbird_music_notation.dart';
import 'package:songbird_score/songbird_score.dart';
import 'package:songbird_smufl/songbird_smufl.dart';

import 'support/showcase.dart';

/// The words under the notes, where one note is sung to more than one
/// syllable: the last vowel of a word run into the first of the next.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadShowcase);

  /// A measure of quarters, each sung to the lyric of [lyrics] at its place,
  /// and each followed by a rest as long when they are to stand [apart].
  StaffLayout staffSungTo(List<Lyric> lyrics, {bool apart = false}) {
    final step = apart ? 2 : 1;
    final measure = Measure(number: '1');
    measure.attributes
      ..time = TimeSignature.simple(lyrics.length * step, 4)
      ..clefs[1] = Clef.treble;
    for (final (index, lyric) in lyrics.indexed) {
      measure.add(
        Chord(
          position: Fraction(index * step, 4),
          rhythm: const RhythmicDuration(NoteType.quarter),
          notes: [Note(pitch: Pitch.parse('A4'))],
          lyrics: [lyric],
        ),
      );
      if (!apart) continue;
      measure.add(
        Rest(
          position: Fraction(index * step + 1, 4),
          rhythm: const RhythmicDuration(NoteType.quarter),
        ),
      );
    }
    final voice = Part(id: 'P1', name: 'Voice')..measures.add(measure);
    return LayoutEngine(
      font: font,
    ).layout(Score(parts: [voice]), width: 80).systems.single.staves.single;
  }

  List<LayoutElement> lyricsOf(StaffLayout staff, Object lyric) => [
    for (final element in staff.elements)
      if (element.role == ElementRole.lyric && identical(element.source, lyric))
        element,
  ]..sort((a, b) => a.bounds.left.compareTo(b.bounds.left));

  test('the syllables that share a note are all printed under it, '
      'run together by an undertie', () {
    // Only the first was printed, and before that all of them as one word.
    final lyric = Lyric(
      text: 'ria',
      joinedSyllables: [JoinedSyllable(text: 'in')],
    );
    final staff = staffSungTo([lyric]);
    final printed = lyricsOf(staff, lyric);
    expect(printed, hasLength(3));
    expect((printed[0] as TextElement).text, 'ria');
    // From the music font, which has one whatever the text is set in.
    expect((printed[1] as GlyphElement).glyph, SmuflGlyphs.lyricsElision);
    expect((printed[2] as TextElement).text, 'in');

    // One after the other on one line, and as a whole under their note.
    // The sign has a little white of its own on either side.
    expect(printed[0].bounds.right, closeTo(printed[1].bounds.left, 0.4));
    expect(printed[1].bounds.right, closeTo(printed[2].bounds.left, 0.4));
    final baselines = printed.whereType<TextElement>().map((e) => e.origin.dy);
    expect(baselines.toSet(), hasLength(1));
    final head = staff.elements.firstWhere(
      (element) => element.role == ElementRole.notehead,
    );
    expect(
      (printed.first.bounds.left + printed.last.bounds.right) / 2,
      closeTo(head.bounds.center.dx, 0.2),
    );
  });

  test('the sign a file writes between two syllables is the one printed', () {
    final lyric = Lyric(
      text: 'ria',
      elision: '_',
      joinedSyllables: [JoinedSyllable(text: 'in')],
    );
    final printed = lyricsOf(staffSungTo([lyric]), lyric);
    expect(printed.whereType<TextElement>().map((element) => element.text), [
      'ria',
      '_',
      'in',
    ]);
    expect(printed.whereType<GlyphElement>(), isEmpty);
  });

  test('a note sung to several syllables is given the room for them', () {
    Lyric crowded() => Lyric(
      text: 'glo',
      joinedSyllables: [
        JoinedSyllable(text: 'ria'),
        JoinedSyllable(text: 'in'),
        JoinedSyllable(text: 'excelsis'),
      ],
    );
    final lyrics = [crowded(), crowded(), crowded()];
    final staff = staffSungTo(lyrics);
    for (var i = 0; i + 1 < lyrics.length; i++) {
      expect(
        lyricsOf(staff, lyrics[i]).last.bounds.right,
        lessThan(lyricsOf(staff, lyrics[i + 1]).first.bounds.left),
        reason: 'the words of note ${i + 1} run into those of the next',
      );
    }
  });

  test('the hyphen after a note follows the last syllable sung on it', () {
    // "ria in-" and then "ex": the word that is carried on is the second.
    final first = Lyric(
      text: 'ria',
      joinedSyllables: [JoinedSyllable(text: 'in', syllabic: Syllabic.begin)],
    );
    final second = Lyric(text: 'ex', syllabic: Syllabic.end);
    // And none after a note whose first syllable begins a word that its
    // second syllable is not part of.
    final third = Lyric(
      text: 'a',
      syllabic: Syllabic.begin,
      joinedSyllables: [JoinedSyllable(text: 'o')],
    );
    final fourth = Lyric(text: 'la');
    // Apart, for a hyphen is only printed where there is room for one.
    final staff = staffSungTo([first, second, third, fourth], apart: true);

    bool isHyphen(LayoutElement element) =>
        element is TextElement && element.text == '-';
    expect(lyricsOf(staff, first).where(isHyphen), hasLength(1));
    expect(lyricsOf(staff, third).where(isHyphen), isEmpty);
    // Which is not for want of room.
    third.joinedSyllables.clear();
    final plain = staffSungTo([first, second, third, fourth], apart: true);
    expect(lyricsOf(plain, third).where(isHyphen), hasLength(1));
  });
}
