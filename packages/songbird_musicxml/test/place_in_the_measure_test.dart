import 'package:songbird_musicxml/songbird_musicxml.dart';
import 'package:songbird_score/songbird_score.dart' as model;
import 'package:test/test.dart';

/// Where in its measure a thing stands once the score has been saved and
/// opened again.
///
/// A file is written a line at a time, each from where the one before it
/// left the cursor. What stands before that point has to be reached by going
/// back: a change of clef under a note that is still sounding, or a note of
/// a line that has not ended when the next one of its voice begins. Written
/// without going back, it lands where the cursor happened to be.
void main() {
  model.Score reopened(model.Score score) =>
      const MusicXmlReader().read(const MusicXmlWriter().write(score));

  /// A piano measure in 4/4 holding [body], with four divisions to a quarter.
  model.Score pianoMeasure(String body) => const MusicXmlReader().read('''
<score-partwise version="4.0">
  <part-list><score-part id="P1"><part-name>Piano</part-name></score-part></part-list>
  <part id="P1"><measure number="1">
  <attributes><divisions>4</divisions><key><fifths>0</fifths></key>
    <time><beats>4</beats><beat-type>4</beat-type></time><staves>2</staves>
    <clef number="1"><sign>G</sign><line>2</line></clef>
    <clef number="2"><sign>F</sign><line>4</line></clef></attributes>
  $body</measure></part>
</score-partwise>
''');

  /// A note of [duration] sixteenths: 4 a quarter, 8 a half, 16 a whole.
  String note(String pitch, int duration, {int? voice = 1, int staff = 1}) {
    final type = const {4: 'quarter', 8: 'half', 16: 'whole'}[duration];
    return '<note>'
        '<pitch><step>${pitch[0]}</step><octave>${pitch[1]}</octave></pitch>'
        '<duration>$duration</duration>'
        '${voice == null ? '' : '<voice>$voice</voice>'}'
        '<type>$type</type><staff>$staff</staff></note>';
  }

  const toTheStart = '<backup><duration>16</duration></backup>';
  const trebleClefInTheLeftHand = '''
<attributes><clef number="2"><sign>G</sign><line>2</line></clef></attributes>''';

  /// A quarter in the bass clef, then three in the treble clef.
  final leftHandThatChangesClef =
      '${note('C3', 4, voice: 5, staff: 2)}$trebleClefInTheLeftHand'
      '${note('C4', 4, voice: 5, staff: 2)}'
      '${note('D4', 4, voice: 5, staff: 2)}'
      '${note('E4', 4, voice: 5, staff: 2)}';

  List<String> placesOfLaterChanges(model.Score score) => [
    for (final change in score.parts.single.measures.single.attributeChanges)
      if (!change.position.isZero) '${change.position}',
  ];

  List<String> notesWithPlaces(model.Score score) => [
    for (final chord
        in score.parts.single.measures.single.eventsInOrder
            .whereType<model.Chord>())
      '${chord.notes.single.pitch}@${chord.position}',
  ];

  group('a change of clef in the left hand stays where it is', () {
    test('under a note the right hand holds and then leaves', () {
      // Two half notes over the left hand's quarters: the change falls a
      // quarter into the first half note, and the right hand has a note
      // after it.
      final before = pianoMeasure(
        '${note('C5', 8)}${note('D5', 8)}$toTheStart$leftHandThatChangesClef',
      );
      expect(placesOfLaterChanges(before), ['1/4']);
      expect(placesOfLaterChanges(reopened(before)), ['1/4']);
    });

    test('under a whole note with a dynamic later in the measure', () {
      final before = pianoMeasure('''
${note('C5', 16)}
<backup><duration>8</duration></backup>
<direction placement="below">
  <direction-type><dynamics><p/></dynamics></direction-type>
  <voice>1</voice><staff>1</staff>
</direction>
<forward><duration>8</duration></forward>
$toTheStart$leftHandThatChangesClef''');
      expect(placesOfLaterChanges(before), ['1/4']);
      expect(placesOfLaterChanges(reopened(before)), ['1/4']);
    });

    test('under a note the first voice holds on the other staff', () {
      // The first voice goes down to the lower staff for a half note. The
      // change of clef falls in the middle of that note.
      final before = pianoMeasure(
        '${note('C5', 4)}${note('C4', 8, staff: 2)}${note('C5', 4)}'
        '$toTheStart${note('C3', 8, voice: 5, staff: 2)}'
        '$trebleClefInTheLeftHand${note('E4', 8, voice: 5, staff: 2)}',
      );
      expect(placesOfLaterChanges(before), ['1/2']);
      expect(placesOfLaterChanges(reopened(before)), ['1/2']);
    });

    test('and so do two changes under two held notes', () {
      const bassClefInTheLeftHand = '''
<attributes><clef number="2"><sign>F</sign><line>4</line></clef></attributes>''';
      final before = pianoMeasure(
        '${note('C5', 8)}${note('D5', 8)}$toTheStart'
        '${note('C3', 4, voice: 5, staff: 2)}$trebleClefInTheLeftHand'
        '${note('C4', 4, voice: 5, staff: 2)}'
        '${note('D4', 4, voice: 5, staff: 2)}$bassClefInTheLeftHand'
        '${note('E3', 4, voice: 5, staff: 2)}',
      );
      expect(placesOfLaterChanges(before), ['1/4', '3/4']);
      expect(placesOfLaterChanges(reopened(before)), ['1/4', '3/4']);
      expect(notesWithPlaces(reopened(before)), notesWithPlaces(before));
    });
  });

  group('two lines that are written as one voice', () {
    test('are each written from where they begin', () {
      // A whole note, and under it two half notes: the file goes back to
      // the start of the measure for them and names no voice for either.
      final before = pianoMeasure(
        '${note('C5', 16, voice: null)}$toTheStart'
        '${note('E4', 8, voice: null)}${note('G4', 8, voice: null)}',
      );
      const places = ['E4@0', 'C5@0', 'G4@1/2'];
      expect(notesWithPlaces(before), unorderedEquals(places));
      expect(notesWithPlaces(reopened(before)), unorderedEquals(places));
    });

    test('keep their places when one of them was made by lengthening a '
        'note over the next', () {
      // What the editor does to the first of four quarters when it is made
      // a half note: the note grows, and the one after it stays put.
      final score = pianoMeasure(
        '${note('C5', 4)}${note('D5', 4)}${note('E5', 4)}${note('F5', 4)}',
      );
      final first = score.parts.single.measures.single.eventsInOrder
          .whereType<model.Chord>()
          .first;
      model.SetDurationCommand(
        event: first,
        rhythm: const model.RhythmicDuration(model.NoteType.half),
      ).apply(score);
      const places = ['C5@0', 'D5@1/4', 'E5@1/2', 'F5@3/4'];
      expect(notesWithPlaces(score), places);
      expect(notesWithPlaces(reopened(score)), places);
    });
  });

  group('a change of clef and key in a measure that holds no note', () {
    // A cello part: a measure in the treble clef, an empty one that ends
    // with the bass clef and two sharps, and a measure of low notes.
    model.Score cello(String emptyMeasure) => const MusicXmlReader().read('''
<score-partwise version="4.0">
  <part-list><score-part id="P1"><part-name>Cello</part-name></score-part></part-list>
  <part id="P1"><measure number="1">
    <attributes><divisions>1</divisions><key><fifths>0</fifths></key>
      <time><beats>4</beats><beat-type>4</beat-type></time>
      <clef><sign>G</sign><line>2</line></clef></attributes>
    <note><pitch><step>C</step><octave>5</octave></pitch><duration>4</duration>
      <voice>1</voice><type>whole</type></note>
  </measure>
  <measure number="2">$emptyMeasure
    <attributes><key><fifths>2</fifths></key>
      <clef><sign>F</sign><line>4</line></clef></attributes></measure>
  <measure number="3"><note><pitch><step>C</step><octave>3</octave></pitch>
    <duration>4</duration><voice>1</voice><type>whole</type></note></measure>
  </part>
</score-partwise>
''');

    String whatTheLastMeasureOpensIn(model.Score score) {
      final context = score.parts.single.contextAtMeasure(2);
      return '${context.clefFor(1).sign.name} clef, '
          '${context.keyFor(1).fifths} sharps';
    }

    test('is kept when the measure is skipped over', () {
      final before = cello('<forward><duration>4</duration></forward>');
      expect(whatTheLastMeasureOpensIn(before), 'f clef, 2 sharps');
      expect(whatTheLastMeasureOpensIn(reopened(before)), 'f clef, 2 sharps');
    });

    test('is kept when the rest of the measure has been deleted', () {
      final score = cello('''
<note><rest measure="yes"/><duration>4</duration><voice>1</voice></note>''');
      final measure = score.parts.single.measures[1];
      model.DeleteEventsCommand(
        measure: measure,
        events: [measure.events.single],
      ).apply(score);
      expect(whatTheLastMeasureOpensIn(reopened(score)), 'f clef, 2 sharps');
    });
  });
}
