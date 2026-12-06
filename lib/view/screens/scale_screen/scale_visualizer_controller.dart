import 'package:flutter/foundation.dart';

import '../../../models/fretboard.dart';
import '../../../models/note_name.dart';
import '../../../models/scale.dart';
import '../../../models/scale_family.dart';
import '../../../models/scale_shape.dart';
import '../../../models/tuning_mode.dart';
import '../../widgets/scale_page_widget/fretboard_view.dart';

/// State behind the scale visualiser.
///
/// A [ChangeNotifier] driving an `AnimatedBuilder`, matching
/// [MetronomeController]. Everything derived — the scale, its notes on the
/// neck, the positions — is recomputed once when a choice changes and then
/// held, because the painter reads all three on every frame and generating
/// the positions walks the neck once per degree.
class ScaleVisualizerController extends ChangeNotifier {
  /// Frets drawn.
  ///
  /// Twenty rather than a guitar's full complement because that is what the
  /// positions need: the set of shapes climbs the neck, and the last one has
  /// to land somewhere with room to spare. Fewer frets and the climb wraps an
  /// octave early, which is the thing [buildScaleShapes] is trying to avoid.
  static const int fretCount = 20;

  ScaleVisualizerController() {
    _rebuild();
    _selectedDegrees = _scale.rootDegrees;
  }

  NoteName _root = const NoteName(0, 0); // C
  ScaleMode _mode = const ScaleMode(ScaleFamily.major, 0);
  TuningMode _tuning = TuningMode.standard;
  bool _preferSharps = false;

  /// Index into [shapes], or null when the whole neck is shown.
  int? _shapeIndex = 0;

  /// Degrees drawn in full colour. The root starts on alone — the screen
  /// opens on the question "where are the roots in this shape".
  Set<int> _selectedDegrees = const {0};

  FretLabel _labelStyle = FretLabel.note;
  FretNote? _selectedNote;

  late Fretboard _fretboard;
  late Scale _scale;
  late List<FretNote> _notes;
  late List<ScaleShape> _shapes;

  NoteName get root => _root;
  ScaleMode get mode => _mode;
  ScaleFamily get family => _mode.family;
  TuningMode get tuning => _tuning;
  bool get preferSharps => _preferSharps;
  Set<int> get selectedDegrees => _selectedDegrees;
  FretLabel get labelStyle => _labelStyle;
  FretNote? get selectedNote => _selectedNote;

  Fretboard get fretboard => _fretboard;
  Scale get scale => _scale;
  List<FretNote> get notes => _notes;
  List<ScaleShape> get shapes => _shapes;

  int? get shapeIndex => _shapeIndex;

  ScaleShape? get shape {
    final index = _shapeIndex;
    if (index == null || index >= _shapes.length) return null;
    return _shapes[index];
  }

  bool get showingWholeNeck => _shapeIndex == null;

  /// The roots offered in the picker, in the chosen accidental.
  List<NoteName> get rootChoices =>
      NoteName.rootChoices(preferSharps: _preferSharps);

  void _rebuild() {
    _fretboard = Fretboard.fromTuning(_tuning, fretCount: fretCount);
    _scale = Scale(root: _root, mode: _mode);
    _notes = _fretboard.notesIn(_scale);
    _shapes = buildScaleShapes(_fretboard, _scale);

    // A tapped note belongs to the scale it was tapped in; once the scale
    // changes it is no longer a note the readout can describe.
    _selectedNote = null;
  }

  /// Rebuilds for a new scale, keeping as much of the player's state as still
  /// means anything.
  void _rebuildForNewScale() {
    final previous = _scale;
    _rebuild();
    _selectedDegrees = _carriedSelection(previous, _scale);

    // A pentatonic has five positions where the major scale had seven.
    final index = _shapeIndex;
    if (index != null && index >= _shapes.length) {
      _shapeIndex = _shapes.isEmpty ? null : _shapes.length - 1;
    }
  }

  /// Carries the highlight across a change of scale by *interval* rather than
  /// by degree index.
  ///
  /// Someone looking at the triad of C major who switches to the pentatonic
  /// wants the triad of the pentatonic, not whichever notes happen to sit at
  /// degrees 0, 2 and 4 — which in a five-note scale are the root, the third
  /// and the sixth.
  Set<int> _carriedSelection(Scale from, Scale to) {
    final wanted = {
      for (final degree in _selectedDegrees)
        if (degree < from.degreeCount) from.intervalNumberAt(degree),
    };

    final carried = to.degreesNumbered(wanted);
    return carried.isEmpty ? to.rootDegrees : carried;
  }

  void selectRoot(NoteName value) {
    if (value == _root) return;
    _root = value;
    _rebuildForNewScale();
    notifyListeners();
  }

  void selectMode(ScaleMode value) {
    if (value == _mode) return;
    _mode = value;
    _rebuildForNewScale();
    notifyListeners();
  }

  /// Switches to another scale, landing on its parent mode — the one the
  /// family is named after, and the only sensible place to arrive.
  void selectFamily(ScaleFamily value) {
    if (value == family) return;
    _mode = value.parentMode;
    _rebuildForNewScale();
    notifyListeners();
  }

  void selectTuning(TuningMode value) {
    if (value.name == _tuning.name) return;
    _tuning = value;
    _rebuild();
    notifyListeners();
  }

  /// Switches the picker between sharp and flat spellings, carrying the
  /// current root across to the same pitch in the new spelling so the
  /// fretboard does not jump to a different key.
  void toggleAccidental() {
    _preferSharps = !_preferSharps;
    final table = _preferSharps ? NoteName.sharpRoots : NoteName.flatRoots;
    _root = table[_root.pitchClass];
    _rebuildForNewScale();
    notifyListeners();
  }

  /// Shows one position, or the whole neck when [index] is null.
  void selectShape(int? index) {
    if (index == _shapeIndex) return;
    _shapeIndex = index;
    _selectedNote = null;
    notifyListeners();
  }

  /// Adds or removes a degree from the highlight.
  ///
  /// Leaving nothing selected would blank the shape, so the last remaining
  /// degree cannot be turned off — tapping it again is treated as "show only
  /// this one", which is what someone repeatedly tapping it is after.
  void toggleDegree(int degree) {
    final next = Set<int>.of(_selectedDegrees);
    if (next.contains(degree)) {
      next.remove(degree);
      if (next.isEmpty) next.add(degree);
    } else {
      next.add(degree);
    }
    _selectedDegrees = next;
    notifyListeners();
  }

  void selectDegrees(Set<int> degrees) {
    if (degrees.isEmpty) return;
    _selectedDegrees = Set<int>.of(degrees);
    notifyListeners();
  }

  void showRootsOnly() => selectDegrees(_scale.rootDegrees);

  /// Root, third and fifth — the triad inside the scale, wherever it sits.
  void showTriad() => selectDegrees(_scale.triadDegrees);

  void showSeventh() => selectDegrees(_scale.seventhDegrees);

  void showAllDegrees() => selectDegrees(_scale.allDegrees);

  void setLabelStyle(FretLabel value) {
    if (value == _labelStyle) return;
    _labelStyle = value;
    notifyListeners();
  }

  void selectNote(FretNote? note) {
    if (note == _selectedNote) return;
    _selectedNote = note;
    notifyListeners();
  }

  /// How many highlighted notes are inside the current view, which is the
  /// number the status bar reports back ('3 roots showing').
  int countOfSelected() {
    final current = shape;
    final pool = current?.notes ?? _notes;
    return pool.where((n) => _selectedDegrees.contains(n.degree)).length;
  }
}
