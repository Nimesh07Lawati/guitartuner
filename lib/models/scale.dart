import 'note_name.dart';
import 'scale_mode.dart';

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

  /// Interval names: 'R', '2', 'b3'...
  final List<String> degreeLabels;

  /// The seven notes, spelled so each letter is used once and in order.
  final List<NoteName> notes;

  /// Degree index for each of the twelve pitch classes, or -1 when that
  /// pitch class is outside the scale. A flat list, indexed directly.
  final List<int> _degreeByPitchClass;

  Scale._(
    this.root,
    this.mode,
    this.semitones,
    this.degreeLabels,
    this.notes,
    this._degreeByPitchClass,
  );

  factory Scale({required NoteName root, required ScaleMode mode}) {
    final semitones = mode.semitones;
    final degreeByPitchClass = List<int>.filled(12, -1);
    final notes = <NoteName>[];

    for (var degree = 0; degree < 7; degree++) {
      final pitchClass = (root.pitchClass + semitones[degree]) % 12;
      degreeByPitchClass[pitchClass] = degree;
      notes.add(root.spell(degree, pitchClass));
    }

    return Scale._(
      root,
      mode,
      semitones,
      mode.degreeLabels,
      notes,
      degreeByPitchClass,
    );
  }

  /// Degree of [midi] within the scale, or -1 if the note is not in it.
  int degreeOf(int midi) => _degreeByPitchClass[midi % 12];

  bool contains(int midi) => degreeOf(midi) >= 0;

  /// Pitch classes in the scale, for callers that only need the set.
  Set<int> get pitchClasses =>
      {for (var degree = 0; degree < 7; degree++) (root.pitchClass + semitones[degree]) % 12};

  NoteName noteAt(int degree) => notes[degree];

  String labelAt(int degree) => degreeLabels[degree];

  /// 'A Dorian', 'F# Lydian'.
  String get name => '${root.text} ${mode.name}';

  /// The major scale this mode is a rotation of — the "parent" key whose
  /// notes it shares. Useful context when someone is looking at D Dorian and
  /// wondering why it has no sharps.
  Scale get parentMajor {
    if (mode.rotation == 0) return this;
    final parentRoot = notes[(7 - mode.rotation) % 7];
    return Scale(root: parentRoot, mode: ScaleMode.ionian);
  }

  /// The notes written out in order: 'D E F G A B C'.
  String get spelling => notes.map((n) => n.text).join(' ');
}
