import 'package:flutter/foundation.dart';

import '../../../models/fretboard.dart';
import '../../../models/note_name.dart';
import '../../../models/scale.dart';
import '../../../models/scale_mode.dart';
import '../../../models/scale_shape.dart';
import '../../../models/tuning_mode.dart';
import '../../widgets/scale_page_widget/fretboard_view.dart';

/// State behind the scale visualiser.
///
/// A [ChangeNotifier] driving an `AnimatedBuilder`, matching
/// [MetronomeController]. Everything derived — the scale, its notes on the
/// neck, the seven positions — is recomputed once when a choice changes and
/// then held, because the painter reads all three on every frame and
/// generating the positions walks the neck seven times over.
class ScaleVisualizerController extends ChangeNotifier {
  /// Frets drawn. Seventeen covers every three-notes-per-string position of
  /// every mode in every key with the top shape still on the neck.
  static const int fretCount = 17;

  ScaleVisualizerController() {
    _rebuild();
  }

  NoteName _root = const NoteName(0, 0); // C
  ScaleMode _mode = ScaleMode.ionian;
  TuningMode _tuning = TuningMode.standard;
  bool _preferSharps = false;

  /// Index into [shapes], or null when the whole neck is shown.
  int? _shapeIndex = 0;

  /// Degrees drawn in full colour. The root starts on alone — the screen
  /// opens on the question "where are the roots in this shape".
  Set<int> _selectedDegrees = {0};

  FretLabel _labelStyle = FretLabel.note;
  FretNote? _selectedNote;

  late Fretboard _fretboard;
  late Scale _scale;
  late List<FretNote> _notes;
  late List<ScaleShape> _shapes;

  NoteName get root => _root;
  ScaleMode get mode => _mode;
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
    _shapes = buildThreeNotePerStringShapes(_fretboard, _scale);

    // A tapped note belongs to the scale it was tapped in; once the scale
    // changes it is no longer a note the readout can describe.
    _selectedNote = null;
  }

  void selectRoot(NoteName value) {
    if (value == _root) return;
    _root = value;
    _rebuild();
    notifyListeners();
  }

  void selectMode(ScaleMode value) {
    if (value == _mode) return;
    _mode = value;
    _rebuild();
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
    _rebuild();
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

  /// Root, third and fifth — the triad inside the mode.
  void showTriad() => selectDegrees({0, 2, 4});

  /// The triad plus its seventh.
  void showSeventh() => selectDegrees({0, 2, 4, 6});

  void showAllDegrees() => selectDegrees({0, 1, 2, 3, 4, 5, 6});

  void showRootsOnly() => selectDegrees({0});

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

  /// How many of the selected degree are inside the current view, which is
  /// the number the panel reports back ('4 roots in this shape').
  int countOfSelected() {
    final current = shape;
    final pool = current?.notes ?? _notes;
    return pool.where((n) => _selectedDegrees.contains(n.degree)).length;
  }
}
