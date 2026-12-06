/// A parent scale and the modes you get by starting on each of its degrees.
///
/// The visualiser was built around the major scale, where "seven notes, three
/// per string, seven positions" could be assumed everywhere. Pentatonics
/// break all three of those at once, so the shape of a scale is described
/// here rather than hard-coded: how many notes it has, which letters it
/// spells them with, and how many go on a string.
class ScaleFamily {
  /// What the picker calls it: 'Major scale', 'Pentatonic'.
  final String name;

  final String description;

  /// How the parent is referred to when naming the key a mode borrows from —
  /// 'major' gives "same notes as Eb major".
  final String parentLabel;

  /// Semitones above the root for each degree of the parent.
  final List<int> intervals;

  /// Letter-cycle steps above the root for each degree of the parent.
  ///
  /// For a seven-note scale this is just 0-6, but a pentatonic skips letters:
  /// C major pentatonic is C D E G A, so its fourth note is four letters up,
  /// not three. Spelling depends on this, and so does naming an interval — a
  /// note three letters up is some kind of fourth whatever its pitch.
  final List<int> letterSteps;

  /// How many notes of the scale go on each string when building positions.
  ///
  /// Three for seven-note scales and two for pentatonics. That is not an
  /// arbitrary preference: it is the number that makes a position repeat
  /// evenly across six strings and land back where it started.
  final int notesPerString;

  final List<ModeInfo> modeInfo;

  const ScaleFamily({
    required this.name,
    required this.description,
    required this.parentLabel,
    required this.intervals,
    required this.letterSteps,
    required this.notesPerString,
    required this.modeInfo,
  });

  int get degreeCount => intervals.length;

  List<ScaleMode> get modes =>
      List<ScaleMode>.generate(degreeCount, (i) => ScaleMode(this, i));

  /// The mode the family is named after — the one the others are rotations of.
  ScaleMode get parentMode => ScaleMode(this, 0);

  static const major = ScaleFamily(
    name: 'Major scale',
    description: 'Seven notes. The modes every other scale is measured against.',
    parentLabel: 'major',
    intervals: [0, 2, 4, 5, 7, 9, 11],
    letterSteps: [0, 1, 2, 3, 4, 5, 6],
    notesPerString: 3,
    modeInfo: [
      ModeInfo('Ionian', 'Major', 'The major scale. Bright and resolved.'),
      ModeInfo('Dorian', '', 'Minor with a natural 6th. Jazzy, hopeful minor.'),
      ModeInfo('Phrygian', '', 'Minor with a flat 2nd. Spanish and dark.'),
      ModeInfo('Lydian', '', 'Major with a sharp 4th. Floating and dreamlike.'),
      ModeInfo('Mixolydian', 'Dominant', 'Major with a flat 7th. Blues, rock and funk.'),
      ModeInfo('Aeolian', 'Natural Minor', 'The natural minor scale. Sad and settled.'),
      ModeInfo('Locrian', '', 'Minor with a flat 2nd and flat 5th. Half-diminished.'),
    ],
  );

  /// The major pentatonic and its five rotations.
  ///
  /// Written as a rotation set like the modes, because that is exactly what
  /// the five guitar "boxes" are: box 5 of A minor pentatonic and box 1 of C
  /// major pentatonic are the same twelve notes under the same fingers.
  static const pentatonic = ScaleFamily(
    name: 'Pentatonic',
    description: 'Five notes, two per string. The rock and blues backbone.',
    parentLabel: 'major pentatonic',
    intervals: [0, 2, 4, 7, 9],
    letterSteps: [0, 1, 2, 4, 5],
    notesPerString: 2,
    modeInfo: [
      ModeInfo('Major Pentatonic', 'Box 1',
          'Major with the 4th and 7th taken out. No wrong notes.'),
      ModeInfo('Egyptian', 'Suspended',
          'Open and unresolved — neither major nor minor.'),
      ModeInfo('Blues Minor', 'Man Gong',
          'The darkest of the five. Minor with a flat 6th.'),
      ModeInfo('Blues Major', 'Ritusen',
          'Bright and folky. Major without the 3rd.'),
      ModeInfo('Minor Pentatonic', 'Box 5',
          'The rock and blues workhorse. Five notes that always fit.'),
    ],
  );

  /// Offered in the picker in this order. Adding a scale is a matter of
  /// adding its intervals, its letters and its mode names here.
  static const List<ScaleFamily> all = [major, pentatonic];

  @override
  bool operator ==(Object other) => other is ScaleFamily && other.name == name;

  @override
  int get hashCode => name.hashCode;
}

/// The name and character of one rotation of a [ScaleFamily].
class ModeInfo {
  final String name;

  /// The familiar second name, where there is one.
  final String alias;

  final String description;

  const ModeInfo(this.name, this.alias, this.description);
}

/// One mode: a family, started from one of its degrees.
class ScaleMode {
  final ScaleFamily family;

  /// Which degree of the parent this mode starts on. 0 is the parent itself.
  final int rotation;

  const ScaleMode(this.family, this.rotation);

  ModeInfo get info => family.modeInfo[rotation];

  String get name => info.name;
  String get alias => info.alias;
  String get description => info.description;

  int get degreeCount => family.degreeCount;

  String get displayName => alias.isEmpty ? name : '$name · $alias';

  /// Semitones above this mode's own root for each of its degrees.
  List<int> get semitones => _rotated(family.intervals, 12);

  /// Letter steps above this mode's own root for each of its degrees.
  List<int> get letterSteps => _rotated(family.letterSteps, 7);

  /// Takes [source] from [rotation] onwards and re-measures it from there,
  /// wrapping at [modulus] — the one operation that turns a parent scale into
  /// any of its modes, used for both pitch and spelling.
  List<int> _rotated(List<int> source, int modulus) {
    final start = source[rotation];
    return List<int>.generate(degreeCount, (i) {
      final value = source[(rotation + i) % degreeCount];
      return (value - start + modulus) % modulus;
    });
  }

  /// The mode starting [steps] degrees above this one in the same parent
  /// scale. Used to name each fretboard position after the mode it begins on.
  ScaleMode shiftedBy(int steps) =>
      ScaleMode(family, (rotation + steps) % degreeCount);

  @override
  bool operator ==(Object other) =>
      other is ScaleMode &&
      other.family == family &&
      other.rotation == rotation;

  @override
  int get hashCode => Object.hash(family, rotation);

  @override
  String toString() => name;
}
