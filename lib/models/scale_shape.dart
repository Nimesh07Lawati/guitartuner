import 'dart:math' as math;

import 'fretboard.dart';
import 'note_name.dart';
import 'scale.dart';
import 'scale_family.dart';

/// One playable position of a scale: the same number of notes on every
/// string, the way positions are normally taught and practised.
///
/// Shape *n* starts on the *n*th degree of the selected scale, so in D Dorian
/// shape 1 starts on D and shape 2 starts on E. That is also why each shape
/// carries a [mode] of its own: the position starting on E inside D Dorian is
/// the E Phrygian shape, and saying so out loud is the whole point of
/// learning the modes as positions rather than as seven unrelated scales.
///
/// The same construction gives the five pentatonic boxes, at two notes per
/// string instead of three — which is the only thing that actually differs
/// between them.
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

/// Builds one position of [scale] per degree, on [board].
///
/// Seven three-note-per-string shapes for a major scale, five two-note-per-
/// string boxes for a pentatonic — the count and the density both come from
/// the scale rather than from this function.
///
/// The shapes are generated rather than stored because the alternative — a
/// table of fret offsets — only holds for standard tuning and for one way of
/// spelling the scale. Generating them means Drop D and DADGAD get correct
/// positions for free, since the arithmetic only ever asks "which fret on
/// this string sounds this note".
List<ScaleShape> buildScaleShapes(Fretboard board, Scale scale) {
  final tones = _scaleTones(board, scale);
  final perString = scale.family.notesPerString;
  final shapes = <ScaleShape>[];

  // Where the previous shape began. Positions are chosen to climb the neck
  // from here rather than each independently, because a shape exists once
  // per octave and picking each one's lowest octave makes the set zig-zag:
  // A minor pentatonic would run 5, 8, 10, 0, 2 instead of 5, 8, 10, 12, 14.
  var floor = 0;

  for (var degree = 0; degree < scale.degreeCount; degree++) {
    final candidates = _positionsStartingOn(degree, tones, board, scale, perString);
    if (candidates.isEmpty) continue;

    final notes = _lowestAtOrAbove(candidates, floor);
    final shape = ScaleShape(
      number: degree + 1,
      mode: scale.mode.shiftedBy(degree),
      startNote: scale.noteAt(degree),
      notes: notes,
    );

    shapes.add(shape);
    floor = shape.minFret;
  }

  return shapes;
}

/// The first position starting at or above [floor], or the lowest one there
/// is when the climb runs off the end of the neck.
///
/// The fallback is not a rare case to be tidied away: a C major scale cannot
/// fit seven ascending three-note-per-string shapes on any real neck, since
/// the first of them already starts at the 8th fret. When the climb runs out
/// the set drops back an octave and carries on, which is what a player does
/// too. [candidates] is ordered low to high.
List<FretNote> _lowestAtOrAbove(List<List<FretNote>> candidates, int floor) {
  for (final candidate in candidates) {
    if (_minFret(candidate) >= floor) return candidate;
  }
  return candidates.first;
}

int _minFret(List<FretNote> notes) =>
    notes.map((n) => n.fret).reduce(math.min);

/// Every note of the scale that the neck can sound, in ascending order, with
/// two octaves of headroom at the top so a position starting high up still
/// has notes left to put on the first string.
List<int> _scaleTones(Fretboard board, Scale scale) {
  final lowest = board.lowestOpenMidi;
  final highest = board.openMidi.reduce((a, b) => a > b ? a : b) + board.fretCount + 24;

  final tones = <int>[];
  for (var midi = lowest; midi <= highest; midi++) {
    if (scale.contains(midi)) tones.add(midi);
  }
  return tones;
}

/// Every octave of the position starting on [degree] that fits the neck,
/// ordered from the lowest up.
///
/// A position exists once per octave and only some of those fit; which one to
/// use is a question about the set as a whole, so it is left to the caller.
/// The shape's fret span is the same in every octave — all six strings shift
/// together — so there is nothing to choose between them but height.
List<List<FretNote>> _positionsStartingOn(
  int degree,
  List<int> tones,
  Fretboard board,
  Scale scale,
  int notesPerString,
) {
  final found = <List<FretNote>>[];

  for (var start = 0; start < tones.length; start++) {
    if (scale.degreeOf(tones[start]) != degree) continue;

    final startFret = tones[start] - board.openMidi[0];
    if (startFret < 0) continue;
    if (startFret > board.fretCount) break;

    final candidate = _position(start, tones, board, scale, notesPerString);
    if (candidate != null) found.add(candidate);
  }

  return found;
}

/// Lays [notesPerString] consecutive scale tones on each string, starting at
/// [start] in [tones]. Returns null if any of them falls off the neck.
List<FretNote>? _position(
  int start,
  List<int> tones,
  Fretboard board,
  Scale scale,
  int notesPerString,
) {
  final notes = <FretNote>[];
  var index = start;

  for (var string = 0; string < board.stringCount; string++) {
    for (var i = 0; i < notesPerString; i++) {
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
