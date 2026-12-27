import 'package:songbird_score/songbird_score.dart';
import 'package:test/test.dart';

void main() {
  group('typing over the words under a note', () {
    late Chord chord;
    late ScoreEditor editor;

    /// Types [text] over the first verse of the note.
    void type(String text, {Syllabic syllabic = Syllabic.single}) =>
        editor.execute(
          SetLyricCommand(
            chord: chord,
            verse: 1,
            text: text,
            syllabic: syllabic,
          ),
        );

    setUp(() {
      chord = Chord(
        position: Fraction.zero,
        rhythm: const RhythmicDuration(NoteType.quarter),
        notes: [Note(pitch: Pitch.parse('C5'))],
      );
      editor = ScoreEditor(
        Score(
          parts: [
            Part(
              id: 'P1',
              name: 'Voice',
              measures: [
                Measure(number: '1', events: [chord]),
              ],
            ),
          ],
        ),
      );
    });

    group('that is sung to two syllables', () {
      setUp(() {
        // The last syllable of "gloria" and the word "in", run together.
        chord.lyrics = [
          Lyric(
            text: 'a',
            syllabic: Syllabic.end,
            joinedSyllables: [JoinedSyllable(text: 'in')],
          ),
        ];
      });

      test('keeps both when one of them is corrected', () {
        type('A\u203Fin');
        final lyric = chord.lyrics.single;
        expect(lyric.text, 'A');
        expect(
          [for (final syllable in lyric.joinedSyllables) syllable.text],
          [
            'in',
          ],
        );
        expect(lyric.printedText, 'A\u203Fin');
      });

      test('and undo gives the note the words it had', () {
        type('A\u203Fin');
        editor.undo();
        expect(chord.lyrics.single.printedText, 'a\u203Fin');
      });

      test('makes one syllable of them when the sign between them is '
          'typed away', () {
        type('ain');
        expect(chord.lyrics.single.text, 'ain');
        expect(chord.lyrics.single.joinedSyllables, isEmpty);
      });

      test('takes a third that is typed after another sign', () {
        type('a\u203Fin\u203Fex');
        expect(chord.lyrics.single.printedText, 'a\u203Fin\u203Fex');
        expect(chord.lyrics.single.joinedSyllables, hasLength(2));
      });
    });

    test('keeps the sign the file joins two syllables with', () {
      chord.lyrics = [
        Lyric(
          text: 'ria',
          elision: '_',
          joinedSyllables: [JoinedSyllable(text: 'in')],
        ),
      ];
      type('Ria_in');
      final lyric = chord.lyrics.single;
      expect(lyric.elision, '_');
      expect(lyric.printedText, 'Ria_in');
    });

    test('keeps the line that runs on from it, its label and its side', () {
      chord.lyrics = [
        Lyric(
          text: 'ah',
          name: 'chorus',
          extend: true,
          placement: Placement.above,
        ),
      ];
      type('oh');
      final lyric = chord.lyrics.single;
      expect(lyric.text, 'oh');
      expect(lyric.name, 'chorus');
      expect(lyric.extend, isTrue);
      expect(lyric.placement, Placement.above);
    });

    test('says of several syllables how the first ends a word and the last '
        'begins one', () {
      // Typed in the middle of a word, with a hyphen after it: the first
      // syllable ends the word before, the last begins the one that goes on.
      type('a\u203Fex', syllabic: Syllabic.middle);
      final lyric = chord.lyrics.single;
      expect(lyric.syllabic, Syllabic.end);
      expect(lyric.syllabicOfLastSyllable, Syllabic.begin);
    });

    test('leaves one syllable where it is told it falls in its word', () {
      type('glo', syllabic: Syllabic.begin);
      expect(chord.lyrics.single.syllabic, Syllabic.begin);
    });

    test('removes the words when nothing is typed', () {
      chord.lyrics = [Lyric(text: 'la')];
      type('');
      expect(chord.lyrics, isEmpty);
    });
  });
}
