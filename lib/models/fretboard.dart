import 'dart:math' as math;

import 'note_name.dart';
import 'scale.dart';
import 'tuning_mode.dart';

/// A single playable note: where it sits, which degree of the scale it is,
/// and what it is called.
class FretNote {
  /// 0 is the lowest-pitched string (the 6th on a standard guitar), matching
  /// the ordering [TuningMode] already uses.
  final int string;

  /// 0 is the open string.
  final int fret;

  final int midi;

  /// 0-6 within the scale this note was generated for.
  final int degree;

  final NoteName name;

  const FretNote({
    required this.string,
    required this.fret,
    required this.midi,
    required this.degree,
    required this.name,
  });

  bool get isRoot => degree == 0;

  /// String number as a player would say it: 6 is the lowest.
  int stringNumber(int stringCount) => stringCount - string;

  /// Compared by value so the painter can tell a genuinely new selection
  /// from the same note arriving as a freshly built object.
  @override
  bool operator ==(Object other) =>
      other is FretNote &&
      other.string == string &&
      other.fret == fret &&
      other.midi == midi &&
      other.degree == degree;

  @override
  int get hashCode => Object.hash(string, fret, midi, degree);

  @override
  String toString() => '${name.text}@s$string f$fret';
}

/// The neck: how the strings are tuned and how many frets to draw.
class Fretboard {
  /// Open-string MIDI numbers, index 0 being the lowest-pitched string.
  final List<int> openMidi;

  /// Highest fret drawn. Fret 0 (open) is always included on top of this.
  final int fretCount;

  const Fretboard({required this.openMidi, this.fretCount = 15});

  /// Builds a neck from one of the app's tunings.
  ///
  /// The tuning is stored as frequencies because that is what the tuner
  /// compares against; here we only care about pitch, so each is rounded to
  /// the nearest semitone. Rounding is safe rather than lossy: every shipped
  /// tuning is equal temperament at A4 = 440Hz, so each frequency is already
  /// within a rounding error of an exact MIDI note.
  factory Fretboard.fromTuning(TuningMode tuning, {int fretCount = 15}) {
    return Fretboard(
      openMidi: tuning.strings.map((s) => midiFromFrequency(s.frequency)).toList(),
      fretCount: fretCount,
    );
  }

  static int midiFromFrequency(double hz) =>
      (69 + 12 * (math.log(hz / 440.0) / math.ln2)).round();

  int get stringCount => openMidi.length;

  int midiAt(int string, int fret) => openMidi[string] + fret;

  /// Lowest open string, which is where position-finding starts.
  int get lowestOpenMidi => openMidi.reduce(math.min);

  /// Every note of [scale] on the whole neck, frets 0 to [fretCount].
  List<FretNote> notesIn(Scale scale) {
    final notes = <FretNote>[];

    for (var string = 0; string < stringCount; string++) {
      for (var fret = 0; fret <= fretCount; fret++) {
        final midi = midiAt(string, fret);
        final degree = scale.degreeOf(midi);
        if (degree < 0) continue;

        notes.add(
          FretNote(
            string: string,
            fret: fret,
            midi: midi,
            degree: degree,
            name: scale.noteAt(degree),
          ),
        );
      }
    }

    return notes;
  }

  /// The open strings, named within [scale] where they belong to it. Used for
  /// the string labels beside the nut, which should read 'E A D G B E' in the
  /// scale's own spelling rather than a fixed sharp-only one.
  List<String> openStringLabels(Scale scale) {
    return List<String>.generate(stringCount, (string) {
      final midi = openMidi[string];
      final degree = scale.degreeOf(midi);
      if (degree >= 0) return scale.noteAt(degree).text;
      // Out-of-scale open strings have no spelling the scale can justify, so
      // they fall back to the preference-free sharp name.
      return NoteName.sharpRoots[midi % 12].text;
    });
  }
}
