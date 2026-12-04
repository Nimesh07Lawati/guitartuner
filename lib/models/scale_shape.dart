import 'fretboard.dart';
import 'note_name.dart';
import 'scale.dart';
import 'scale_mode.dart';

/// One playable position of a scale: three notes on every string, the way
/// positions are normally taught and practised.
///
/// Shape *n* starts on the *n*th degree of the selected scale, so in D Dorian
/// shape 1 starts on D and shape 2 starts on E. That is also why each shape
/// carries a [mode] of its own: the position starting on E inside D Dorian is
/// the E Phrygian shape, and saying so out loud is the whole point of
/// learning the modes as positions rather than as seven unrelated scales.
class ScaleShape {
  /// 1-based, as shown to the player.
  final int number;

  /// The mode this position begins on.
  final ScaleMode mode;

  /// The note it begins on, spelled within the parent scale.
  final NoteName startNote;

  final List<FretNote> notes;

  final int minFret;
  final int maxFret;

  /// string * 64 + fret for every note in the shape, so the painter can ask
  /// "is this fret in the shape" without scanning the list for each of the
  /// hundred-odd positions it draws.
  final Set<int> _positions;

  ScaleShape._({
    required this.number,
    required this.mode,
    required this.startNote,
    required this.notes,
    required this.minFret,
    required this.maxFret,
    required Set<int> positions,
  }) : _positions = positions;

  factory ScaleShape({
    required int number,
    required ScaleMode mode,
    required NoteName startNote,
    required List<FretNote> notes,
  }) {
    var min = notes.first.fret;
    var max = notes.first.fret;
    final positions = <int>{};

    for (final note in notes) {
      if (note.fret < min) min = note.fret;
      if (note.fret > max) max = note.fret;
      positions.add(_key(note.string, note.fret));
    }

    return ScaleShape._(
      number: number,
      mode: mode,
      startNote: startNote,
      notes: notes,
      minFret: min,
      maxFret: max,
      positions: positions,
    );
  }

  static int _key(int string, int fret) => string * 64 + fret;

  bool contains(int string, int fret) => _positions.contains(_key(string, fret));

  String get label => 'Shape $number';

  /// 'E Phrygian' — what this position is when taken on its own terms.
  String get subtitle => '${startNote.text} ${mode.name}';

  String get fretRange => minFret == maxFret
      ? 'Fret $minFret'
      : 'Frets $minFret–$maxFret';

  /// Roots inside the shape. These are what the player anchors to, so the
  /// view calls them out separately from the rest of the notes.
  Iterable<FretNote> get roots => notes.where((n) => n.isRoot);
}

/// Builds the seven three-notes-per-string positions of [scale] on [board].
///
/// The shapes are generated rather than stored because the alternative — a
/// table of fret offsets — only holds for standard tuning and for one way of
/// spelling the scale. Generating them means Drop D and DADGAD get correct
/// positions for free, since the arithmetic only ever asks "which fret on
/// this string sounds this note".
List<ScaleShape> buildThreeNotePerStringShapes(Fretboard board, Scale scale) {
  final tones = _scaleTones(board, scale);
  final shapes = <ScaleShape>[];

  for (var degree = 0; degree < 7; degree++) {
    final notes = _bestPositionStartingOn(degree, tones, board, scale);
    if (notes == null) continue;

    shapes.add(
      ScaleShape(
        number: degree + 1,
        mode: scale.mode.shiftedBy(degree),
        startNote: scale.noteAt(degree),
        notes: notes,
      ),
    );
  }

  return shapes;
}

/// Every note of the scale that the neck can sound, in ascending order, with
/// an octave of headroom at the top so a position starting high up still has
/// three notes to put on the first string.
List<int> _scaleTones(Fretboard board, Scale scale) {
  final lowest = board.lowestOpenMidi;
  final highest = board.openMidi.reduce((a, b) => a > b ? a : b) + board.fretCount + 24;

  final tones = <int>[];
  for (var midi = lowest; midi <= highest; midi++) {
    if (scale.contains(midi)) tones.add(midi);
  }
  return tones;
}

/// Picks the octave of the position that actually fits the neck.
///
/// A position starting on a given degree exists once per octave, and on a
/// 17-fret neck only one or two of those octaves fit. Candidates are scored
/// on the fret span first — a tight shape is the one a hand can hold — and
/// then on how low on the neck it sits, which keeps the seven shapes spread
/// along the neck in degree order instead of bunching at the top.
List<FretNote>? _bestPositionStartingOn(
  int degree,
  List<int> tones,
  Fretboard board,
  Scale scale,
) {
  List<FretNote>? best;
  var bestScore = 0;

  for (var start = 0; start < tones.length; start++) {
    if (scale.degreeOf(tones[start]) != degree) continue;

    final startFret = tones[start] - board.openMidi[0];
    if (startFret < 0) continue;
    if (startFret > board.fretCount) break;

    final candidate = _position(start, tones, board, scale);
    if (candidate == null) continue;

    var min = candidate.first.fret;
    var max = candidate.first.fret;
    for (final note in candidate) {
      if (note.fret < min) min = note.fret;
      if (note.fret > max) max = note.fret;
    }

    // Lower is better: span dominates, with the starting fret as the
    // tie-break between two equally compact octaves.
    final score = (max - min) * 100 + min;
    if (best == null || score < bestScore) {
      best = candidate;
      bestScore = score;
    }
  }

  return best;
}

/// Lays three consecutive scale tones on each string, starting at [start] in
/// [tones]. Returns null if any of them falls off the neck.
List<FretNote>? _position(
  int start,
  List<int> tones,
  Fretboard board,
  Scale scale,
) {
  final notes = <FretNote>[];
  var index = start;

  for (var string = 0; string < board.stringCount; string++) {
    for (var i = 0; i < 3; i++) {
      if (index >= tones.length) return null;

      final midi = tones[index++];
      final fret = midi - board.openMidi[string];
      if (fret < 0 || fret > board.fretCount) return null;

      final noteDegree = scale.degreeOf(midi);
      notes.add(
        FretNote(
          string: string,
          fret: fret,
          midi: midi,
          degree: noteDegree,
          name: scale.noteAt(noteDegree),
        ),
      );
    }
  }

  return notes;
}
