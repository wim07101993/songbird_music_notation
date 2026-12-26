import 'package:songbird_musicxml/songbird_musicxml.dart';
import 'package:songbird_score/demo.dart';
import 'package:songbird_score/songbird_score.dart' as model;
import 'package:test/test.dart';

/// What a file says about how a note is to be written, beyond which note it
/// is: the size it is printed at, the parentheses round it, whether a curve
/// is drawn whole, the line that follows a direction, the fingers a guitarist
/// is to use, and the measures of rest that are printed as one.
///
/// None of it changes what is played, which is how it came to be dropped on
/// the way in: a reader that only keeps what sounds loses all of it without
/// anything looking wrong until the page is compared with the original.
void main() {
  const source = '''
<score-partwise version="4.0">
  <part-list><score-part id="P1"><part-name>Guitar</part-name></score-part></part-list>
  <part id="P1">
    <measure number="1">
      <attributes><divisions>4</divisions>
        <time><beats>4</beats><beat-type>4</beat-type></time>
        <clef><sign>G</sign><line>2</line></clef>
        <measure-style><multiple-rest>2</multiple-rest></measure-style>
      </attributes>
      <note><rest measure="yes"/><duration>16</duration><voice>1</voice></note>
    </measure>
    <measure number="2">
      <note><rest measure="yes"/><duration>16</duration><voice>1</voice></note>
    </measure>
    <measure number="3">
      <direction placement="above">
        <direction-type><words>C II</words></direction-type>
        <direction-type>
          <bracket type="start" number="1" line-end="none" line-type="dashed"/>
        </direction-type>
      </direction>
      <note><pitch><step>C</step><octave>5</octave></pitch><duration>4</duration>
        <voice>1</voice><type size="cue">quarter</type>
        <notations><slur number="1" type="start" line-type="dashed"/></notations>
      </note>
      <note><pitch><step>D</step><octave>5</octave></pitch><duration>4</duration>
        <tie type="start"/><voice>1</voice><type>quarter</type>
        <accidental parentheses="yes">natural</accidental>
        <notehead parentheses="yes">normal</notehead>
        <notations>
          <tied type="start" line-type="dotted"/>
          <slur number="1" type="stop"/>
        </notations>
      </note>
      <note><pitch><step>D</step><octave>5</octave></pitch><duration>4</duration>
        <tie type="stop"/><voice>1</voice><type>quarter</type>
        <notations>
          <tied type="stop"/>
          <technical>
            <harmonic><natural/></harmonic>
            <fingering>2</fingering><pluck>m</pluck><string>3</string>
          </technical>
        </notations>
      </note>
      <direction placement="above">
        <direction-type>
          <bracket type="stop" number="1" line-end="down"/>
        </direction-type>
      </direction>
      <note><pitch><step>E</step><octave>4</octave></pitch><duration>4</duration>
        <voice>1</voice><type>quarter</type>
        <notations><technical><fingering>1</fingering></technical></notations>
      </note>
      <note><chord/><pitch><step>G</step><octave>4</octave></pitch>
        <duration>4</duration><voice>1</voice><type>quarter</type>
        <notations><technical>
          <fingering>3</fingering><pluck>i</pluck><string>2</string>
        </technical></notations>
      </note>
    </measure>
  </part>
</score-partwise>
''';

  model.Score read(String xml) {
    final result = const MusicXmlReader().readDocument(
      MusicXmlDocument.parse(xml),
    );
    expect(result.warnings, isEmpty);
    return result.score;
  }

  // Both as the file was written and after a trip through the model and
  // back: what the reader keeps, the writer has to say again.
  final sources = {
    'read from a file': () => source,
    'written back out': () => const MusicXmlWriter().write(read(source)),
  };

  for (final MapEntry(key: how, value: xml) in sources.entries) {
    group(how, () {
      late model.Part part;
      late List<model.Chord> chords;

      setUp(() {
        part = read(xml()).parts.single;
        chords = part.measures[2].events.whereType<model.Chord>().toList();
      });

      test('a note keeps the size it is printed at', () {
        expect(chords[0].size, model.NoteSize.cue);
        expect(chords[0].isCueSized, isTrue);
        // Small, but played: a `<cue/>` note is the one that is not.
        expect(chords[0].cue, isFalse);
        expect(chords[1].size, model.NoteSize.full);
        expect(chords[1].isCueSized, isFalse);
      });

      test('a note and its accidental keep their parentheses', () {
        final note = chords[1].notes.single;
        expect(note.parentheses, isTrue);
        expect(note.accidental!.type, model.AccidentalType.natural);
        expect(note.accidental!.parentheses, isTrue);
        expect(chords[0].notes.single.parentheses, isFalse);
      });

      test('a slur and a tie keep the line they are drawn in', () {
        final slur = part.spanners.whereType<model.Slur>().single;
        expect(slur.lineStyle, model.LineStyle.dashed);
        expect(identical(slur.start, chords[0]), isTrue);
        expect(identical(slur.end, chords[1]), isTrue);

        final tie = part.spanners.whereType<model.Tie>().single;
        expect(tie.lineStyle, model.LineStyle.dotted);
      });

      test('a note keeps how it is fingered', () {
        final note = chords[2].notes.single;
        expect(note.fingering, '2');
        expect(note.pluck, 'm');
        expect(note.string, 3);
        expect(note.harmonic, model.Harmonic.natural);

        // Nothing leaks on to the notes around it.
        final plain = chords[1].notes.single;
        expect(plain.fingering, isNull);
        expect(plain.pluck, isNull);
        expect(plain.string, isNull);
        expect(plain.harmonic, isNull);
      });

      test('each note of a chord keeps its own', () {
        final notes = chords[3].sortedNotes;
        expect(notes.map((note) => note.fingering), ['1', '3']);
        expect(notes.map((note) => note.pluck), [null, 'i']);
        expect(notes.map((note) => note.string), [null, 2]);
      });

      test('the line after a barré is kept, with both its ends', () {
        final directions = part.measures[2].events
            .whereType<model.Direction>()
            .toList();
        expect(directions, hasLength(2));

        final [opening, closing] = directions;
        expect(opening.position, model.Fraction.zero);
        expect(opening.placement, model.Placement.above);
        expect(opening.types, hasLength(2));
        expect((opening.types[0] as model.WordsDirection).text, 'C II');
        final start = opening.types[1] as model.BracketDirection;
        expect(start.type, model.BracketType.start);
        expect(start.number, 1);
        expect(start.lineEnd, model.LineEnd.none);
        expect(start.lineStyle, model.LineStyle.dashed);

        expect(closing.position, model.Fraction(3, 4));
        final stop = closing.types.single as model.BracketDirection;
        expect(stop.type, model.BracketType.stop);
        expect(stop.number, 1);
        expect(stop.lineEnd, model.LineEnd.down);
      });

      test('the measures of rest are still said to be written as one', () {
        expect(part.measures, hasLength(3));
        final styles = part.measures.first.attributesOrNull!.measureStyles;
        expect(styles.map((style) => style.multipleRest), [2]);
        expect(part.measures[1].attributesOrNull?.measureStyles ?? [], isEmpty);
      });
    });
  }

  test('each of them is written in the element a reader looks for it in', () {
    final written = const MusicXmlWriter().write(read(source));
    for (final expected in const [
      '<type size="cue">quarter</type>',
      '<notehead parentheses="yes">',
      '<accidental parentheses="yes">natural</accidental>',
      '<slur',
      'line-type="dashed"',
      'line-type="dotted"',
      '<bracket',
      'line-end="down"',
      '<fingering>2</fingering>',
      '<pluck>m</pluck>',
      '<string>3</string>',
      '<harmonic>',
      '<multiple-rest>2</multiple-rest>',
    ]) {
      expect(written, contains(expected));
    }
    // A solid curve is not said to be solid: it is what a curve is.
    expect(written, isNot(contains('line-type="solid"')));
  });

  group('a note that ends one tie and begins the next', () {
    // Three notes held as one, the middle one carrying a `<tied>` for the
    // tie it ends and another for the one it begins.
    String held({required String first, required String second}) =>
        '''
<score-partwise version="4.0">
  <part-list><score-part id="P1"><part-name>Guitar</part-name></score-part></part-list>
  <part id="P1">
    <measure number="1">
      <attributes><divisions>4</divisions>
        <time><beats>3</beats><beat-type>4</beat-type></time>
        <clef><sign>G</sign><line>2</line></clef>
      </attributes>
      <note><pitch><step>A</step><octave>4</octave></pitch><duration>4</duration>
        <tie type="start"/><voice>1</voice><type>quarter</type>
        <notations><tied type="start"$first/></notations>
      </note>
      <note><pitch><step>A</step><octave>4</octave></pitch><duration>4</duration>
        <tie type="stop"/><tie type="start"/><voice>1</voice><type>quarter</type>
        <notations><tied type="stop"/><tied type="start"$second/></notations>
      </note>
      <note><pitch><step>A</step><octave>4</octave></pitch><duration>4</duration>
        <tie type="stop"/><voice>1</voice><type>quarter</type>
        <notations><tied type="stop"/></notations>
      </note>
    </measure>
  </part>
</score-partwise>
''';

    List<model.LineStyle> stylesOf(String xml) {
      final part = read(xml).parts.single;
      final events = part.measures.single.events;
      final ties = part.spanners.whereType<model.Tie>().toList()
        ..sort(
          (a, b) => events.indexOf(a.start).compareTo(events.indexOf(b.start)),
        );
      return [for (final tie in ties) tie.lineStyle];
    }

    const cases = {
      'a whole tie and then a dashed one': (
        first: '',
        second: ' line-type="dashed"',
        styles: [model.LineStyle.solid, model.LineStyle.dashed],
      ),
      'a dotted tie and then a whole one': (
        first: ' line-type="dotted"',
        second: '',
        styles: [model.LineStyle.dotted, model.LineStyle.solid],
      ),
    };

    for (final MapEntry(key: name, value: written) in cases.entries) {
      test('keeps $name apart when read', () {
        expect(
          stylesOf(held(first: written.first, second: written.second)),
          written.styles,
        );
      });

      test('keeps $name apart when written back out', () {
        final xml = const MusicXmlWriter().write(
          read(held(first: written.first, second: written.second)),
        );
        expect(stylesOf(xml), written.styles);
        // The line a tie is drawn in is said where the tie starts, and
        // nowhere else.
        expect(
          RegExp('<tied[^>]*type="stop"[^>]*line-type').hasMatch(xml),
          isFalse,
        );
        expect(
          RegExp('<tied[^>]*line-type[^>]*type="stop"').hasMatch(xml),
          isFalse,
        );
      });
    }
  });

  test('a note under an 8va gets its stem from where it is written', () {
    // A file gives the pitch a note sounds at and may leave its stem to the
    // reader. Under the line these are written an octave lower, below the
    // middle of the staff; after it the same two notes are written above.
    String quarter(String step) =>
        '<note><pitch><step>$step</step><octave>5</octave></pitch>'
        '<duration>1</duration><voice>1</voice><type>quarter</type></note>';
    String octaveShift(String type) =>
        '''
<direction placement="above"><direction-type>
  <octave-shift type="$type" size="8" number="1"/>
</direction-type></direction>
''';
    final measures = read('''
<score-partwise version="4.0">
  <part-list><score-part id="P1"><part-name>Flute</part-name></score-part></part-list>
  <part id="P1">
    <measure number="1">
      <attributes><divisions>1</divisions>
        <time><beats>2</beats><beat-type>4</beat-type></time>
        <clef><sign>G</sign><line>2</line></clef>
      </attributes>
      ${octaveShift('down')}${quarter('G')}${quarter('A')}${octaveShift('stop')}
    </measure>
    <measure number="2">${quarter('G')}${quarter('A')}</measure>
  </part>
</score-partwise>
''').parts.single.measures;
    List<model.StemDirection> stemsOf(model.Measure measure) => [
      for (final chord in measure.events.whereType<model.Chord>()) chord.stem,
    ];
    expect(stemsOf(measures[0]), [
      model.StemDirection.up,
      model.StemDirection.up,
    ]);
    expect(stemsOf(measures[1]), [
      model.StemDirection.down,
      model.StemDirection.down,
    ]);
  });

  test('a note under an 8va gets its accidental from where it is written', () {
    // F sharp on the top line, then under the line an F natural that sounds
    // an octave higher and is written on that same top line. The file leaves
    // the accidentals to the reader, and read as two notes an octave apart
    // the second was given none: it was printed as another F sharp.
    String quarter(int octave, {bool sharp = false}) =>
        '<note><pitch><step>F</step>${sharp ? '<alter>1</alter>' : ''}'
        '<octave>$octave</octave></pitch>'
        '<duration>1</duration><voice>1</voice><type>quarter</type></note>';
    String octaveShift(String type) =>
        '''
<direction placement="above"><direction-type>
  <octave-shift type="$type" size="8" number="1"/>
</direction-type></direction>
''';
    final measure = read('''
<score-partwise version="4.0">
  <part-list><score-part id="P1"><part-name>Flute</part-name></score-part></part-list>
  <part id="P1">
    <measure number="1">
      <attributes><divisions>1</divisions>
        <time><beats>2</beats><beat-type>4</beat-type></time>
        <clef><sign>G</sign><line>2</line></clef>
      </attributes>
      ${quarter(5, sharp: true)}
      ${octaveShift('down')}${quarter(6)}${octaveShift('stop')}
    </measure>
  </part>
</score-partwise>
''').parts.single.measures.single;
    expect(
      [
        for (final chord in measure.events.whereType<model.Chord>())
          chord.notes.single.accidental?.type,
      ],
      [model.AccidentalType.sharp, model.AccidentalType.natural],
    );
  });

  test('the showcase keeps every one of its cases through a file', () {
    /// Everything this file is about, for each note and direction of
    /// [score], in the order it is written.
    List<String> detailsOf(model.Score score) {
      final details = <String>[];
      for (final part in score.parts) {
        for (final (index, measure) in part.measures.indexed) {
          final at = '${part.id} $index';
          for (final style
              in measure.attributesOrNull?.measureStyles ??
                  const <model.MeasureStyle>[]) {
            details.add('$at rests ${style.multipleRest}');
          }
          for (final event in measure.eventsInOrder) {
            switch (event) {
              case final model.Chord chord:
                final notes = [
                  for (final note in chord.sortedNotes)
                    [
                      '${note.pitch}',
                      if (note.parentheses) '()',
                      if (note.accidental?.parentheses ?? false) '(acc)',
                      'f${note.fingering}',
                      'p${note.pluck}',
                      's${note.string}',
                      'h${note.harmonic?.name}',
                    ].join(' '),
                ];
                details.add(
                  '$at ${chord.position} v${chord.voice} ${chord.size.name} '
                  '${notes.join(', ')}',
                );
              case final model.Direction direction:
                final types = [
                  for (final type in direction.types)
                    switch (type) {
                      final model.BracketDirection bracket =>
                        'bracket ${bracket.type.name} ${bracket.number} '
                            '${bracket.lineEnd.name} ${bracket.lineStyle.name}',
                      final model.OctaveShiftDirection shift =>
                        'octave ${shift.type.name} ${shift.size}',
                      final model.WordsDirection words => 'words ${words.text}',
                      final model.MetronomeDirection tempo =>
                        'tempo ${tempo.beatUnit.name} ${tempo.beatUnitDots} '
                            '${tempo.perMinute}',
                      _ => '${type.runtimeType}',
                    },
                ];
                details.add(
                  '$at ${direction.position} ${direction.placement.name} '
                  '${types.join(', ')}',
                );
              case final model.Harmony harmony:
                details.add('$at ${harmony.position} chord ${harmony.symbol}');
              default:
            }
          }
        }
        for (final spanner in part.spanners) {
          switch (spanner) {
            case final model.Slur slur:
              details.add('${part.id} slur ${slur.lineStyle.name}');
            case final model.Tie tie:
              details.add('${part.id} tie ${tie.lineStyle.name}');
            default:
          }
        }
      }
      return details;
    }

    final showcase = buildShowcaseScore();
    final written = const MusicXmlWriter().write(showcase);
    final again = read(written);
    expect(detailsOf(again), detailsOf(showcase));

    // And the details are there to be kept.
    final details = detailsOf(showcase).join('\n');
    for (final expected in const [
      'rests 2',
      ' cue ',
      ' ()',
      ' (acc)',
      'bracket start 1 none dashed',
      'bracket stop 1 down solid',
      'octave down 8',
      'words D.S. al Coda',
      'tempo quarter 1 58',
      'chord N.C.',
      'slur dashed',
      'tie dotted',
      ' hnatural',
      ' pp ',
      ' f2 ',
      ' s5 ',
    ]) {
      expect(details, contains(expected));
    }
  });
}
