import 'package:songbird_score/src/edit/command.dart';
import 'package:songbird_score/src/model/event.dart';
import 'package:songbird_score/src/model/notations.dart';
import 'package:songbird_score/src/model/score.dart';

/// Sets or clears the text of one verse under a chord.
///
/// A note may be sung to several syllables, run together by a sign: the
/// undertie, or the sign the lyric that is replaced joins its own with.
/// [text] is what [Lyric.printedText] gives, signs included, and is taken
/// apart at them again. The lyric that is replaced also hands on the line
/// that runs on from it, its label and the side it is printed on.
class SetLyricCommand extends EditCommand {
  SetLyricCommand({
    required this.chord,
    required this.verse,
    required this.text,
    this.syllabic = Syllabic.single,
  });

  final Chord chord;

  /// Which verse, counting from 1.
  final int verse;

  /// What is printed under the note, or an empty string to remove it.
  final String text;

  /// Where what is printed falls within its words: whether it goes on from
  /// the note before, and whether it goes on into the note after.
  final Syllabic syllabic;

  List<Lyric>? _previous;

  @override
  String get label => 'Edit lyric';

  @override
  void apply(Score score) {
    _previous ??= [for (final lyric in chord.lyrics) lyric.copy()];
    final replaced = chord.lyrics
        .where((lyric) => lyric.number == verse)
        .firstOrNull;
    final updated = [...chord.lyrics];
    updated.removeWhere((lyric) => lyric.number == verse);

    // The sign after each syllable of the lyric that is replaced, as it is
    // kept and as it is printed: one that is left open prints the undertie.
    const undertie = '\u203F';
    final signsBefore = replaced == null
        ? const <String?>[]
        : [
            replaced.elision,
            for (final syllable in replaced.joinedSyllables) syllable.elision,
          ];
    final printedSigns = {
      undertie,
      for (final sign in signsBefore)
        if (sign != null && sign.isNotEmpty) sign,
    };

    // The syllables that were typed, each with the sign typed after it.
    final syllables = <(String, String?)>[];
    var rest = text;
    while (rest.isNotEmpty) {
      String? sign;
      var signAt = rest.length;
      for (final candidate in printedSigns) {
        final at = rest.indexOf(candidate);
        if (at >= 0 && at < signAt) {
          sign = candidate;
          signAt = at;
        }
      }
      final syllable = rest.substring(0, signAt);
      if (syllable.isNotEmpty) syllables.add((syllable, sign));
      rest = rest.substring(signAt + (sign?.length ?? 0));
    }

    if (syllables.isNotEmpty) {
      /// The sign to keep after syllable [index]: the one that stood there
      /// where it prints as what was typed, so that a sign left open stays
      /// open, and otherwise what was typed.
      String? signAfter(int index) {
        final (_, typed) = syllables[index];
        if (typed == null || index == syllables.length - 1) return null;
        final before = signsBefore.elementAtOrNull(index);
        final printedBefore = before == null || before.isEmpty
            ? undertie
            : before;
        if (index < signsBefore.length && printedBefore == typed) return before;
        return typed == undertie ? null : typed;
      }

      final goesOnFromTheNoteBefore =
          syllabic == Syllabic.middle || syllabic == Syllabic.end;
      final goesOnIntoTheNoteAfter =
          syllabic == Syllabic.begin || syllabic == Syllabic.middle;
      final (first, _) = syllables.first;
      updated.add(
        Lyric(
          text: first,
          number: verse,
          // Of several syllables only the first can end a word begun before
          // the note, and only the last can begin one that goes on after it.
          syllabic: syllables.length == 1
              ? syllabic
              : goesOnFromTheNoteBefore
              ? Syllabic.end
              : Syllabic.single,
          name: replaced?.name,
          extend: replaced?.extend ?? false,
          elision: signAfter(0),
          joinedSyllables: [
            for (var index = 1; index < syllables.length; index++)
              JoinedSyllable(
                text: syllables[index].$1,
                syllabic:
                    index == syllables.length - 1 && goesOnIntoTheNoteAfter
                    ? Syllabic.begin
                    : Syllabic.single,
                elision: signAfter(index),
              ),
          ],
          placement: replaced?.placement ?? Placement.below,
        ),
      );
    }
    updated.sort((a, b) => a.number.compareTo(b.number));
    chord.lyrics = updated;
  }

  @override
  void revert(Score score) {
    final previous = _previous;
    if (previous != null) chord.lyrics = previous;
  }
}
