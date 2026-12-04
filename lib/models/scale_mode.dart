/// One of the seven modes of the major scale.
///
/// Every mode here is a *rotation* of the major scale rather than its own
/// list of intervals, and the interval labels are derived by comparing that
/// rotation back to major. Hand-typed interval tables are the usual source of
/// quiet errors in this kind of screen — one wrong semitone and the shapes,
/// the note names and the highlighting all agree with each other while being
/// wrong together. Deriving them means there is exactly one fact to get
/// right, and it is the major scale.
class ScaleMode {
  /// Scale-degree the mode starts on within its parent major scale:
  /// 0 for Ionian, 1 for Dorian, and so on.
  final int rotation;

  /// The Greek name, which is how the mode is selected and labelled.
  final String name;

  /// The familiar alias, where there is one ("Major", "Natural Minor").
  final String alias;

  /// A sentence on how it sounds, shown under the picker.
  final String description;

  const ScaleMode({
    required this.rotation,
    required this.name,
    required this.alias,
    required this.description,
  });

  /// The one table this file depends on: semitones above the root for the
  /// seven degrees of a major scale.
  static const List<int> majorSemitones = [0, 2, 4, 5, 7, 9, 11];

  /// Semitones above this mode's own root for each of its seven degrees.
  List<int> get semitones {
    final start = majorSemitones[rotation];
    return List<int>.generate(7, (i) {
      final parent = majorSemitones[(rotation + i) % 7];
      return (parent - start + 12) % 12;
    });
  }

  /// Interval names for the seven degrees — 'R', '2', 'b3' and so on.
  ///
  /// Each degree keeps its number (a third stays a third) and gains an
  /// accidental only where it differs from the major scale, which is how
  /// guitarists actually name them. The accidentals are ASCII for the reason
  /// given on [NoteName]: Android's default font cannot draw ♭ or ♯.
  List<String> get degreeLabels {
    final intervals = semitones;
    return List<String>.generate(7, (i) {
      if (i == 0) return 'R';
      final difference = intervals[i] - majorSemitones[i];
      if (difference == 0) return '${i + 1}';
      final symbol = difference < 0 ? 'b' : '#';
      return '$symbol${i + 1}';
    });
  }

  /// Short label for the interval chips, same as [degreeLabels].
  String labelFor(int degree) => degreeLabels[degree];

  String get displayName => alias.isEmpty ? name : '$name · $alias';

  static const ionian = ScaleMode(
    rotation: 0,
    name: 'Ionian',
    alias: 'Major',
    description: 'The major scale. Bright and resolved.',
  );

  static const dorian = ScaleMode(
    rotation: 1,
    name: 'Dorian',
    alias: '',
    description: 'Minor with a natural 6th. Jazzy, hopeful minor.',
  );

  static const phrygian = ScaleMode(
    rotation: 2,
    name: 'Phrygian',
    alias: '',
    description: 'Minor with a flat 2nd. Spanish and dark.',
  );

  static const lydian = ScaleMode(
    rotation: 3,
    name: 'Lydian',
    alias: '',
    description: 'Major with a sharp 4th. Floating and dreamlike.',
  );

  static const mixolydian = ScaleMode(
    rotation: 4,
    name: 'Mixolydian',
    alias: 'Dominant',
    description: 'Major with a flat 7th. Blues, rock and funk.',
  );

  static const aeolian = ScaleMode(
    rotation: 5,
    name: 'Aeolian',
    alias: 'Natural Minor',
    description: 'The natural minor scale. Sad and settled.',
  );

  static const locrian = ScaleMode(
    rotation: 6,
    name: 'Locrian',
    alias: '',
    description: 'Minor with a flat 2nd and flat 5th. Half-diminished.',
  );

  /// In scale-degree order, so the picker reads Ionian through Locrian the
  /// way the modes are taught.
  static const List<ScaleMode> all = [
    ionian,
    dorian,
    phrygian,
    lydian,
    mixolydian,
    aeolian,
    locrian,
  ];

  /// The mode starting [steps] degrees above this one in the same parent
  /// major scale. Used to name each fretboard position after the mode it
  /// begins on.
  ScaleMode shiftedBy(int steps) => all[(rotation + steps) % 7];
}
