import 'note_name.dart';
import 'scale_family.dart';

/// A mode anchored to a root: everything the fretboard needs to decide
/// whether a given note belongs, which degree it is, and what to call it.
///
/// The spellings and lookups are computed once in the constructor because the
/// painter asks about every fret on every repaint — six strings by sixteen
/// frets is a hundred-odd queries per frame, and none of them should be doing
/// modular arithmetic over a list.
class Scale {
  final NoteName root;
  final ScaleMode mode;

  /// Semitones above the root for each degree.
  final List<int> semitones;

  /// Interval numbers, 1-7: a 'third' is 3 whether it is major or flat. Taken
  /// from the letter the degree is spelled with, which is what makes a
  /// Lydian ♯4 a fourth and a Locrian ♭5 a fifth even though both are six
  /// semitones up.
  final List<int> intervalNumbers;

  /// Interval names: 'R', '2', 'b3'...
  final List<String> degreeLabels;

  /// The scale's notes, spelled so each takes the letter its interval implies.
  final List<NoteName> notes;

  /// Degree index for each of the twelve pitch classes, or -1 when that
  /// pitch class is outside the scale. A flat list, indexed directly.
  final List<int> _degreeByPitchClass;

  Scale._(
    this.root,
    this.mode,
    this.semitones,
    this.intervalNumbers,
    this.degreeLabels,
    this.notes,
    this._degreeByPitchClass,
  );

  factory Scale({required NoteName root, required ScaleMode mode}) {
    final semitones = mode.semitones;
    final letterSteps = mode.letterSteps;
    final count = mode.degreeCount;

    final degreeByPitchClass = List<int>.filled(12, -1);
    final notes = <NoteName>[];
    final numbers = <int>[];
    final labels = <String>[];

    for (var degree = 0; degree < count; degree++) {
      final pitchClass = (root.pitchClass + semitones[degree]) % 12;
      degreeByPitchClass[pitchClass] = degree;

      final steps = letterSteps[degree];
      notes.add(root.spell(steps, pitchClass));
      numbers.add(steps + 1);
      labels.add(_label(steps, semitones[degree]));
    }

    return Scale._(
      root,
      mode,
      semitones,
      numbers,
      labels,
      notes,
      degreeByPitchClass,
    );
  }

  /// Names one degree by how far its letter is from the root and how that
  /// compares with the major scale's note on the same letter.
  ///
  /// Deriving it this way rather than from the semitone count alone is what
  /// separates a ♯4 from a ♭5: both are six semitones, but the one spelled
  /// on the fourth letter is a sharpened fourth.
  static String _label(int letterSteps, int semitones) {
    if (letterSteps == 0 && semitones == 0) return 'R';

    final natural = NoteName.letterSemitones[letterSteps];
    final difference = ((semitones - natural + 18) % 12) - 6;
    final number = letterSteps + 1;

    if (difference == 0) return '$number';
    final symbol = difference < 0 ? 'b' : '#';
    return '${symbol * difference.abs()}$number';
  }

  int get degreeCount => notes.length;

  ScaleFamily get family => mode.family;

  /// Degree of [midi] within the scale, or -1 if the note is not in it.
  int degreeOf(int midi) => _degreeByPitchClass[midi % 12];

  bool contains(int midi) => degreeOf(midi) >= 0;

  NoteName noteAt(int degree) => notes[degree];

  String labelAt(int degree) => degreeLabels[degree];

  int intervalNumberAt(int degree) => intervalNumbers[degree];

  /// 'A Dorian', 'F# Lydian', 'E Minor Pentatonic'.
  String get name => '${root.text} ${mode.name}';

  /// The notes written out in order: 'D E F G A B C'.
  String get spelling => notes.map((n) => n.text).join(' ');

  /// The parent scale this mode is a rotation of — the key whose notes it
  /// borrows. Useful context when someone is looking at D Dorian and
  /// wondering why it has no sharps.
  Scale get parent {
    if (mode.rotation == 0) return this;
    final parentRoot = notes[degreeCount - mode.rotation];
    return Scale(root: parentRoot, mode: mode.family.parentMode);
  }

  /// 'Same notes as Eb major'. Null for a parent scale, which borrows from
  /// nothing and would only be told it shares its notes with itself.
  String? get parentNote {
    if (mode.rotation == 0) return null;
    return 'Same notes as ${parent.root.text} ${mode.family.parentLabel}';
  }

  /// Degrees whose interval number is one of [numbers].
  ///
  /// How the highlight presets are expressed, because "the 1, 3 and 5" has to
  /// mean different degree indices in different scales: in minor pentatonic
  /// the fifth is the fourth note of the scale, not the fifth.
  Set<int> degreesNumbered(Set<int> numbers) {
    return {
      for (var degree = 0; degree < degreeCount; degree++)
        if (numbers.contains(intervalNumbers[degree])) degree,
    };
  }

  Set<int> get rootDegrees => {0};

  /// Root, third and fifth, whatever this scale's happen to be.
  Set<int> get triadDegrees => degreesNumbered({1, 3, 5});

  /// The triad plus the seventh. Equal to [triadDegrees] in scales that have
  /// no seventh at all, which is why the view checks before offering it.
  Set<int> get seventhDegrees => degreesNumbered({1, 3, 5, 7});

  Set<int> get allDegrees =>
      {for (var degree = 0; degree < degreeCount; degree++) degree};
}
