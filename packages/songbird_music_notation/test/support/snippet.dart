import 'package:songbird_musicxml/songbird_musicxml.dart';
import 'package:songbird_score/songbird_score.dart';

/// A one-part score read from MusicXML, given the `<measure>` elements of its
/// part.
///
/// For the tests that are about a mark as a file writes it: the reading is
/// half of what can go wrong with one, and a score built in Dart skips it.
Score scoreOfMeasures(String measures) => const MusicXmlReader().read('''
<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="4.0">
  <part-list>
    <score-part id="P1"><part-name>Guitar</part-name></score-part>
  </part-list>
  <part id="P1">$measures</part>
</score-partwise>
''');

/// The `<attributes>` a part opens with: four divisions to the quarter, 4/4,
/// and the clef and key asked for, followed by [more].
String attributesXml({
  String clef = 'G',
  int line = 2,
  int fifths = 0,
  String more = '',
}) =>
    '<attributes><divisions>4</divisions>'
    '<key><fifths>$fifths</fifths></key>'
    '<time><beats>4</beats><beat-type>4</beat-type></time>'
    '<clef><sign>$clef</sign><line>$line</line></clef>'
    '$more</attributes>';

/// One `<note>`.
///
/// [pitch] is written as `C5`, `F#4` or `Bb3`, and [duration] counts
/// divisions, of which [attributesXml] puts four to the quarter. The rest are
/// the children of the note a test is about, each as the XML it is written
/// in.
String noteXml(
  String pitch, {
  String type = 'quarter',
  int duration = 4,
  int dots = 0,
  int voice = 1,
  bool chord = false,
  String size = '',
  String ties = '',
  String accidental = '',
  String stem = '',
  String notehead = '',
  String beams = '',
  String notations = '',
}) {
  final match = RegExp(r'^([A-G])([#b]?)(\d)$').firstMatch(pitch)!;
  final alter = switch (match[2]) {
    '#' => '<alter>1</alter>',
    'b' => '<alter>-1</alter>',
    _ => '',
  };
  return '<note>'
      '${chord ? '<chord/>' : ''}'
      '<pitch><step>${match[1]}</step>$alter<octave>${match[3]}</octave></pitch>'
      '<duration>$duration</duration>'
      '$ties'
      '<voice>$voice</voice>'
      '<type${size.isEmpty ? '' : ' size="$size"'}>$type</type>'
      '${'<dot/>' * dots}'
      '$accidental'
      '${stem.isEmpty ? '' : '<stem>$stem</stem>'}'
      '$notehead'
      '$beams'
      '${notations.isEmpty ? '' : '<notations>$notations</notations>'}'
      '</note>';
}

/// A measure in which nothing is played: one whole-measure rest.
const String restMeasureXml =
    '<note><rest measure="yes"/><duration>16</duration><voice>1</voice></note>';
