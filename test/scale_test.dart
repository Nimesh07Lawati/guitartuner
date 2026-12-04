import 'package:flutter_test/flutter_test.dart';
import 'package:guitartuner/models/fretboard.dart';
import 'package:guitartuner/models/note_name.dart';
import 'package:guitartuner/models/scale.dart';
import 'package:guitartuner/models/scale_mode.dart';
import 'package:guitartuner/models/scale_shape.dart';
import 'package:guitartuner/models/tuning_mode.dart';

Scale scaleOf(String root, ScaleMode mode) {
  final name = NoteName.sharpRoots.firstWhere((n) => n.text == root,
      orElse: () => NoteName.flatRoots.firstWhere((n) => n.text == root));
  return Scale(root: name, mode: mode);
}

void main() {
  group('modes are rotations of the major scale', () {
    test('every mode has the intervals it is taught with', () {
      expect(ScaleMode.ionian.semitones, [0, 2, 4, 5, 7, 9, 11]);
      expect(ScaleMode.dorian.semitones, [0, 2, 3, 5, 7, 9, 10]);
      expect(ScaleMode.phrygian.semitones, [0, 1, 3, 5, 7, 8, 10]);
      expect(ScaleMode.lydian.semitones, [0, 2, 4, 6, 7, 9, 11]);
      expect(ScaleMode.mixolydian.semitones, [0, 2, 4, 5, 7, 9, 10]);
      expect(ScaleMode.aeolian.semitones, [0, 2, 3, 5, 7, 8, 10]);
      expect(ScaleMode.locrian.semitones, [0, 1, 3, 5, 6, 8, 10]);
    });

    test('degree labels name the alteration, not the semitone', () {
      expect(ScaleMode.ionian.degreeLabels, ['R', '2', '3', '4', '5', '6', '7']);
      expect(
        ScaleMode.dorian.degreeLabels,
        ['R', '2', 'b3', '4', '5', '6', 'b7'],
      );
      expect(
        ScaleMode.lydian.degreeLabels,
        ['R', '2', '3', '#4', '5', '6', '7'],
      );
      expect(
        ScaleMode.locrian.degreeLabels,
        ['R', 'b2', 'b3', '4', 'b5', 'b6', 'b7'],
      );
    });

    test('shifting by a degree lands on the next mode', () {
      expect(ScaleMode.dorian.shiftedBy(1), ScaleMode.phrygian);
      expect(ScaleMode.locrian.shiftedBy(1), ScaleMode.ionian);
      expect(ScaleMode.ionian.shiftedBy(5), ScaleMode.aeolian);
    });
  });

  group('spelling', () {
    test('a major scale uses each letter once, in order', () {
      expect(scaleOf('C', ScaleMode.ionian).spelling, 'C D E F G A B');
      expect(scaleOf('G', ScaleMode.ionian).spelling, 'G A B C D E F#');
      // The case a pitch-class-only model gets wrong: F major has a B flat,
      // never an A sharp.
      expect(scaleOf('F', ScaleMode.ionian).spelling, 'F G A Bb C D E');
      expect(scaleOf('Bb', ScaleMode.ionian).spelling, 'Bb C D Eb F G A');
    });

    test('sharp keys keep their sharps, including the awkward ones', () {
      // F# major really does contain an E sharp.
      expect(
        scaleOf('F#', ScaleMode.ionian).spelling,
        'F# G# A# B C# D# E#',
      );
    });

    test('modes are spelled from their own root', () {
      expect(scaleOf('D', ScaleMode.dorian).spelling, 'D E F G A B C');
      expect(scaleOf('E', ScaleMode.phrygian).spelling, 'E F G A B C D');
      expect(scaleOf('A', ScaleMode.aeolian).spelling, 'A B C D E F G');
      expect(scaleOf('G', ScaleMode.mixolydian).spelling, 'G A B C D E F');
    });

    test('a mode names the major scale it came from', () {
      expect(scaleOf('D', ScaleMode.dorian).parentMajor.name, 'C Ionian');
      expect(scaleOf('E', ScaleMode.phrygian).parentMajor.name, 'C Ionian');
      expect(scaleOf('A', ScaleMode.aeolian).parentMajor.name, 'C Ionian');
      expect(scaleOf('C', ScaleMode.ionian).parentMajor.name, 'C Ionian');
    });

    test('degree lookup covers the scale and nothing else', () {
      final cMajor = scaleOf('C', ScaleMode.ionian);

      expect(cMajor.degreeOf(60), 0); // C4
      expect(cMajor.degreeOf(64), 2); // E4
      expect(cMajor.degreeOf(67), 4); // G4
      expect(cMajor.degreeOf(61), -1); // C#4 is not in C major
      expect(cMajor.contains(72), isTrue); // octaves count
    });
  });

  group('fretboard', () {
    test('tunings round to the semitone they were written as', () {
      final board = Fretboard.fromTuning(TuningMode.standard);
      expect(board.openMidi, [40, 45, 50, 55, 59, 64]);

      expect(Fretboard.fromTuning(TuningMode.dropD).openMidi.first, 38);
      expect(Fretboard.fromTuning(TuningMode.dropC).openMidi.first, 36);
    });

    test('open string labels are spelled by the scale when it owns them', () {
      final board = Fretboard.fromTuning(TuningMode.standard);

      // F major has a B flat, but the open 2nd string sounds a B natural,
      // which is outside the scale — so it keeps its own plain name rather
      // than being relabelled to the scale's nearest note.
      expect(
        board.openStringLabels(scaleOf('F', ScaleMode.ionian)),
        ['E', 'A', 'D', 'G', 'B', 'E'],
      );
    });

    test('generated notes are all in the scale and on the neck', () {
      final board = Fretboard.fromTuning(TuningMode.standard, fretCount: 12);
      final scale = scaleOf('A', ScaleMode.aeolian);
      final notes = board.notesIn(scale);

      for (final note in notes) {
        expect(note.fret, inInclusiveRange(0, 12));
        expect(scale.contains(note.midi), isTrue);
        expect(note.degree, scale.degreeOf(note.midi));
        expect(note.name, scale.noteAt(note.degree));
      }

      // Seven of every twelve frets, over six strings of thirteen positions.
      expect(notes.length, 6 * 8);
      expect(notes.where((n) => n.isRoot).length, greaterThan(3));
    });
  });

  group('three-notes-per-string positions', () {
    final board = Fretboard.fromTuning(TuningMode.standard, fretCount: 17);

    test('there are seven, one starting on each degree', () {
      final scale = scaleOf('C', ScaleMode.ionian);
      final shapes = buildThreeNotePerStringShapes(board, scale);

      expect(shapes.length, 7);
      for (var i = 0; i < 7; i++) {
        expect(shapes[i].number, i + 1);
        expect(shapes[i].startNote, scale.noteAt(i));
        expect(shapes[i].notes.first.degree, i);
      }
    });

    test('each position names the mode it begins on', () {
      final shapes =
          buildThreeNotePerStringShapes(board, scaleOf('D', ScaleMode.dorian));

      expect(shapes[0].subtitle, 'D Dorian');
      expect(shapes[1].subtitle, 'E Phrygian');
      expect(shapes[2].subtitle, 'F Lydian');
      expect(shapes[6].subtitle, 'C Ionian');
    });

    test('three notes on every string, ascending, all in the scale', () {
      final scale = scaleOf('G', ScaleMode.mixolydian);

      for (final shape in buildThreeNotePerStringShapes(board, scale)) {
        expect(shape.notes.length, 18);

        for (var string = 0; string < 6; string++) {
          expect(shape.notes.where((n) => n.string == string).length, 3);
        }

        for (var i = 1; i < shape.notes.length; i++) {
          expect(
            shape.notes[i].midi,
            greaterThan(shape.notes[i - 1].midi),
            reason: 'a position runs upward through the scale',
          );
        }

        for (final note in shape.notes) {
          expect(scale.contains(note.midi), isTrue);
          expect(note.fret, inInclusiveRange(0, 17));
        }
      }
    });

    test('positions stay inside a hand span and contain their root', () {
      for (final mode in ScaleMode.all) {
        for (final root in NoteName.sharpRoots) {
          final scale = Scale(root: root, mode: mode);
          final shapes = buildThreeNotePerStringShapes(board, scale);

          expect(shapes.length, 7, reason: '${scale.name} should have 7 shapes');

          for (final shape in shapes) {
            expect(
              shape.maxFret - shape.minFret,
              lessThanOrEqualTo(7),
              reason: '${scale.name} ${shape.label} spans too far to hold',
            );
            expect(
              shape.roots, isNotEmpty,
              reason: '${scale.name} ${shape.label} has no root to anchor to',
            );
          }
        }
      }
    });

    test('the home position of C major sits where it is taught', () {
      final shapes =
          buildThreeNotePerStringShapes(board, scaleOf('C', ScaleMode.ionian));

      // Root on the 6th string, 8th fret.
      expect(shapes[0].minFret, 8);
      expect(shapes[0].notes.first.fret, 8);
      expect(shapes[0].notes.first.string, 0);

      // The position starting on E is the open one.
      expect(shapes[2].minFret, 0);
    });

    test('positions work in an altered tuning', () {
      final dropD = Fretboard.fromTuning(TuningMode.dropD, fretCount: 17);
      final shapes =
          buildThreeNotePerStringShapes(dropD, scaleOf('D', ScaleMode.dorian));

      expect(shapes.length, 7);
      for (final shape in shapes) {
        expect(shape.notes.length, 18);
        for (final note in shape.notes) {
          // The 6th string is tuned down, so the same note is two frets up.
          expect(note.fret, dropD.midiAt(note.string, note.fret) - dropD.openMidi[note.string]);
          expect(note.fret, inInclusiveRange(0, 17));
        }
      }
    });
  });
}
