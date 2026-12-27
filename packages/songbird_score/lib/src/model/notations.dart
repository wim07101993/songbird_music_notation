/// Where a mark sits relative to the staff or note it belongs to.
enum Placement { above, below }

/// Which way a stem points.
enum StemDirection { up, down, none, double }

/// How the line of a slur, a tie or a bracket is drawn.
///
/// A broken line says the mark is optional or editorial: a slur that only
/// applies to the second verse, a tie the editor added.
enum LineStyle { solid, dashed, dotted }

/// The size a note is printed at.
///
/// Separate from being a cue: a cue is another instrument's line, shown small
/// and not played, while a note can be printed small and still be played —
/// an optional note, an alternative for a second verse.
enum NoteSize { full, cue, graceCue, large }

/// Whether a harmonic is played on an open string or a stopped one, where
/// the source says.
enum Harmonic { natural, artificial, unspecified }

/// The accidental symbols MusicXML can print, including the microtonal and
/// historical ones.
enum AccidentalType {
  sharp('sharp'),
  natural('natural'),
  flat('flat'),
  doubleSharp('double-sharp'),
  sharpSharp('sharp-sharp'),
  flatFlat('flat-flat'),
  naturalSharp('natural-sharp'),
  naturalFlat('natural-flat'),
  quarterFlat('quarter-flat'),
  quarterSharp('quarter-sharp'),
  threeQuartersFlat('three-quarters-flat'),
  threeQuartersSharp('three-quarters-sharp'),
  sharpDown('sharp-down'),
  sharpUp('sharp-up'),
  naturalDown('natural-down'),
  naturalUp('natural-up'),
  flatDown('flat-down'),
  flatUp('flat-up'),
  doubleSharpDown('double-sharp-down'),
  doubleSharpUp('double-sharp-up'),
  flatFlatDown('flat-flat-down'),
  flatFlatUp('flat-flat-up'),
  arrowDown('arrow-down'),
  arrowUp('arrow-up'),
  tripleSharp('triple-sharp'),
  tripleFlat('triple-flat'),
  slashQuarterSharp('slash-quarter-sharp'),
  slashSharp('slash-sharp'),
  slashFlat('slash-flat'),
  doubleSlashFlat('double-slash-flat'),
  sharp1('sharp-1'),
  sharp2('sharp-2'),
  sharp3('sharp-3'),
  sharp5('sharp-5'),
  flat1('flat-1'),
  flat2('flat-2'),
  flat3('flat-3'),
  flat4('flat-4'),
  sori('sori'),
  koron('koron'),
  other('other');

  const AccidentalType(
    this.xmlName,
  );

  final String xmlName;

  /// How much this symbol alters the pitch, in semitones. `null` for symbols
  /// whose meaning depends on the tuning system in use.
  double? get semitones => switch (this) {
    AccidentalType.sharp => 1,
    AccidentalType.natural => 0,
    AccidentalType.flat => -1,
    AccidentalType.doubleSharp || AccidentalType.sharpSharp => 2,
    AccidentalType.flatFlat => -2,
    AccidentalType.tripleSharp => 3,
    AccidentalType.tripleFlat => -3,
    AccidentalType.quarterSharp => 0.5,
    AccidentalType.quarterFlat => -0.5,
    AccidentalType.threeQuartersSharp => 1.5,
    AccidentalType.threeQuartersFlat => -1.5,
    AccidentalType.naturalSharp => 1,
    AccidentalType.naturalFlat => -1,
    _ => null,
  };

  /// The plain accidental that expresses [semitones], if there is one.
  static AccidentalType? forAlteration(double semitones) => switch (semitones) {
    0 => AccidentalType.natural,
    1 => AccidentalType.sharp,
    -1 => AccidentalType.flat,
    2 => AccidentalType.doubleSharp,
    -2 => AccidentalType.flatFlat,
    3 => AccidentalType.tripleSharp,
    -3 => AccidentalType.tripleFlat,
    0.5 => AccidentalType.quarterSharp,
    -0.5 => AccidentalType.quarterFlat,
    1.5 => AccidentalType.threeQuartersSharp,
    -1.5 => AccidentalType.threeQuartersFlat,
    _ => null,
  };

  static AccidentalType? fromXmlName(String name) {
    for (final value in AccidentalType.values) {
      if (value.xmlName == name) return value;
    }
    return null;
  }
}

/// A printed accidental, as distinct from the alteration it implies.
///
/// A note can be altered without printing anything (the key signature already
/// said so) and can print a courtesy accidental that alters nothing.
class Accidental {
  const Accidental(
    this.type, {
    this.cautionary = false,
    this.editorial = false,
    this.parentheses = false,
    this.bracket = false,
  });

  final AccidentalType type;

  /// Printed as a reminder, usually in parentheses.
  final bool cautionary;

  /// An editor's suggestion rather than the composer's marking.
  final bool editorial;

  final bool parentheses;
  final bool bracket;

  Accidental copyWith({
    AccidentalType? type,
    bool? cautionary,
    bool? editorial,
    bool? parentheses,
    bool? bracket,
  }) => Accidental(
    type ?? this.type,
    cautionary: cautionary ?? this.cautionary,
    editorial: editorial ?? this.editorial,
    parentheses: parentheses ?? this.parentheses,
    bracket: bracket ?? this.bracket,
  );

  @override
  bool operator ==(Object other) =>
      other is Accidental &&
      type == other.type &&
      cautionary == other.cautionary &&
      editorial == other.editorial &&
      parentheses == other.parentheses &&
      bracket == other.bracket;

  @override
  int get hashCode =>
      Object.hash(type, cautionary, editorial, parentheses, bracket);

  @override
  String toString() => 'Accidental(${type.xmlName})';
}

/// Notehead shapes.
enum NoteheadShape {
  normal('normal'),
  slash('slash'),
  triangle('triangle'),
  diamond('diamond'),
  square('square'),
  cross('cross'),
  x('x'),
  circleX('circle-x'),
  invertedTriangle('inverted triangle'),
  arrowDown('arrow down'),
  arrowUp('arrow up'),
  circled('circled'),
  slashed('slashed'),
  backSlashed('back slashed'),
  cluster('cluster'),
  rectangle('rectangle'),
  none('none'),
  doWhole('do'),
  re('re'),
  mi('mi'),
  fa('fa'),
  faUp('fa up'),
  so('so'),
  la('la'),
  ti('ti'),
  other('other');

  const NoteheadShape(
    this.xmlName,
  );

  final String xmlName;

  static NoteheadShape? fromXmlName(String name) {
    for (final value in NoteheadShape.values) {
      if (value.xmlName == name) return value;
    }
    return null;
  }
}

/// One beam at one beaming level.
enum BeamState { begin, end, forwardHook, backwardHook, continueBeam }

/// A beam at a given level, where level 1 is the beam closest to the noteheads.
class Beam {
  const Beam({
    required this.level,
    required this.state,
  });

  final int level;
  final BeamState state;

  @override
  bool operator ==(Object other) =>
      other is Beam && level == other.level && state == other.state;

  @override
  int get hashCode => Object.hash(level, state);

  @override
  String toString() => 'Beam($level, ${state.name})';
}

/// Marks attached directly to a notehead or stem.
enum Articulation {
  accent,
  strongAccent,
  staccato,
  tenuto,
  detachedLegato,
  staccatissimo,
  spiccato,
  scoop,
  plop,
  doit,
  falloff,
  breathMark,
  caesura,
  stress,
  unstress,
  softAccent,
  otherArticulation,
}

/// Ornament signs printed above or below a note.
enum Ornament {
  trillMark,
  turn,
  delayedTurn,
  invertedTurn,
  delayedInvertedTurn,
  verticalTurn,
  invertedVerticalTurn,
  shake,
  wavyLine,
  mordent,
  invertedMordent,
  schleifer,
  haydn,
  otherOrnament,
}

/// Instrument-specific technique markings.
enum Technical {
  upBow,
  downBow,
  harmonic,
  openString,
  thumbPosition,
  fingering,
  pluck,
  doubleTongue,
  tripleTongue,
  stopped,
  snapPizzicato,
  fret,
  string,
  hammerOn,
  pullOff,
  bend,
  tap,
  heel,
  toe,
  fingernails,
  hole,
  arrow,
  handbell,
  brassBend,
  flip,
  smear,
  open,
  halfMuted,
  harmonMute,
  golpe,
  otherTechnical,
}

/// How far something that can be covered is open: a hole of a wind
/// instrument, the stem of a harmon mute.
enum Openness { open, half, closed }

/// The half that is closed, of something that is half open.
enum ClosedHalf { right, bottom, left, top }

/// The line a bend is drawn as.
enum BendShape { angled, curved }

/// How far a string is bent, as guitar music and tablature write it.
///
/// A string that is bent and let back again has two of these on the one
/// note: the bend, and after it the release.
class Bend {
  const Bend({
    required this.semitones,
    this.preBend = false,
    this.release = false,
    this.withBar,
    this.shape,
  });

  /// How far the pitch moves: two for a bend of a whole tone, a half for a
  /// quarter tone. Below zero where the string is let back, which a release
  /// does by as much as the bend before it went up.
  final double semitones;

  /// Whether the string is bent before it is struck, so that the note
  /// begins at the bent pitch.
  final bool preBend;

  /// Whether this lets a bent string back, rather than bending it.
  final bool release;

  /// How a bend made with the bar at the bridge is written, in the file's
  /// own words: `scoop`, `dip`. Empty where the file says only that the bar
  /// is used, and null where it is not.
  final String? withBar;

  final BendShape? shape;
}

/// A hole of a wind instrument and how far a finger covers it.
class Hole {
  const Hole({
    required this.openness,
    this.closedHalf,
    this.type,
    this.shape,
  });

  final Openness openness;

  /// Which half is covered, of a hole that is half open.
  final ClosedHalf? closedHalf;

  /// Which hole it is, in the file's own words: the thumb hole of a
  /// recorder, a hole of a tin whistle.
  final String? type;

  /// The shape its sign is drawn in where that is not a circle, in the
  /// file's own words.
  final String? shape;
}

/// Which way an arrow points.
enum ArrowDirection {
  left,
  up,
  right,
  down,
  northwest,
  northeast,
  southeast,
  southwest,
  leftRight,
  upDown,
  northwestSoutheast,
  northeastSouthwest,
  other,
}

/// How the shaft and the head of an arrow are drawn.
enum ArrowStyle { single, double, filled, hollow, paired, combined, other }

/// Which way an arrow that goes round in a circle turns.
enum ArrowRotation { clockwise, anticlockwise }

/// An arrow over a note, for the way a hand, a bow or a mallet is to move.
class Arrow {
  /// An arrow that points in [direction].
  const Arrow({
    required ArrowDirection this.direction,
    this.style,
    this.headOnly = false,
    this.smuflGlyph,
  }) : rotation = null;

  /// An arrow that goes round in a circle.
  const Arrow.circular(ArrowRotation this.rotation, {this.smuflGlyph})
    : direction = null,
      style = null,
      headOnly = false;

  /// Null for an arrow that goes round in a circle.
  final ArrowDirection? direction;

  final ArrowStyle? style;

  /// Whether only the head is drawn, without a shaft.
  final bool headOnly;

  /// Null for an arrow that points one way.
  final ArrowRotation? rotation;

  /// The name of the SMuFL glyph the file asks for, where it asks for one.
  final String? smuflGlyph;
}

/// The ways of ringing a handbell that have a sign of their own.
enum HandbellTechnique {
  belltree,
  damp,
  echo,
  gyro,
  handMartellato,
  malletLift,
  malletTable,
  martellato,
  martellatoLift,
  mutedMartellato,
  pluckLift,
  swing,
}

/// How far the hand covers the stem of a harmon mute.
class HarmonMute {
  const HarmonMute({required this.openness, this.closedHalf});

  final Openness openness;

  /// Which half is covered, of a stem that is half open.
  final ClosedHalf? closedHalf;
}

/// One of a player's two hands.
enum Hand { left, right }

/// A note sounded by tapping its string against the fretboard.
class Tap {
  const Tap({this.text = '', this.hand});

  /// What is written over the note, `T` or `+` as a rule. Empty where the
  /// file leaves the sign to be chosen, by [hand] if it names one.
  final String text;

  final Hand? hand;
}

/// A way of playing a note that there is no name for here, kept as what is
/// printed for it.
class OtherTechnical {
  const OtherTechnical({this.text = '', this.smuflGlyph});

  /// The words printed at the note. Empty where a sign stands for them.
  final String text;

  /// The name of the SMuFL glyph printed at the note, where the file gives
  /// one.
  final String? smuflGlyph;
}

/// The fermata shapes.
enum FermataShape {
  normal,
  angled,
  square,
  doubleAngled,
  doubleSquare,
  doubleDot,
  halfCurve,
  curlew,
}

/// A hold over a note, rest or barline.
class Fermata {
  const Fermata({
    this.shape = FermataShape.normal,
    this.placement = Placement.above,
  });

  final FermataShape shape;
  final Placement placement;
}

/// Which end of a two-note tremolo or how many strokes a single-note tremolo
/// carries.
enum TremoloKind { single, start, stop, unmeasured }

class Tremolo {
  const Tremolo({
    this.marks = 3,
    this.kind = TremoloKind.single,
  });

  /// Number of strokes drawn through or between the stems.
  final int marks;
  final TremoloKind kind;
}

/// A syllable sung on the same note as the one before it, the two run
/// together as the last vowel of one word and the first of the next are.
class JoinedSyllable {
  JoinedSyllable({
    required this.text,
    this.syllabic = Syllabic.single,
    this.elision,
  });

  /// The syllable itself.
  String text;

  /// Where the syllable falls within its word.
  Syllabic syllabic;

  /// Character joining this syllable to the next, where another follows on
  /// the note.
  String? elision;

  JoinedSyllable copy() =>
      JoinedSyllable(text: text, syllabic: syllabic, elision: elision);
}

/// A syllable of text under a note.
class Lyric {
  Lyric({
    required this.text,
    this.number = 1,
    this.syllabic = Syllabic.single,
    this.name,
    this.extend = false,
    this.elision,
    List<JoinedSyllable>? joinedSyllables,
    this.placement = Placement.below,
  }) : joinedSyllables = joinedSyllables ?? [];

  /// The syllable itself: the first of them, where the note is sung to
  /// several.
  String text;

  /// Which verse this syllable belongs to.
  int number;

  /// Where the syllable falls within its word, which decides whether a hyphen
  /// is drawn after it. Where the note is sung to several, the hyphen after
  /// the note is decided by the last of them: [syllabicOfLastSyllable].
  Syllabic syllabic;

  /// An optional label such as `chorus`.
  String? name;

  /// Whether a melisma line extends from this syllable.
  bool extend;

  /// Character joining this syllable to the next when two land on one note.
  ///
  /// Empty or null where the sign is left to whoever prints it, which is
  /// then the undertie.
  String? elision;

  /// The syllables sung on this note after the first, each run together with
  /// the one before it.
  List<JoinedSyllable> joinedSyllables;

  Placement placement;

  /// What is printed under the note: its syllables in order, with the sign
  /// of their elision between each two.
  String get printedText {
    final printed = StringBuffer(text);
    var sign = elision;
    for (final syllable in joinedSyllables) {
      printed
        ..write(sign == null || sign.isEmpty ? '\u203F' : sign)
        ..write(syllable.text);
      sign = syllable.elision;
    }
    return printed.toString();
  }

  /// Where the last syllable on the note falls within its word, which is
  /// what decides whether a hyphen is drawn after the note.
  Syllabic get syllabicOfLastSyllable =>
      joinedSyllables.lastOrNull?.syllabic ?? syllabic;

  Lyric copy() => Lyric(
    text: text,
    number: number,
    syllabic: syllabic,
    name: name,
    extend: extend,
    elision: elision,
    joinedSyllables: [for (final syllable in joinedSyllables) syllable.copy()],
    placement: placement,
  );
}

enum Syllabic { single, begin, end, middle }

/// Whether a note starts or stops a tie, or both.
enum TieState { none, start, stop, stopStart }
