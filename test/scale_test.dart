import 'package:flutter_test/flutter_test.dart';
import 'package:guitartuner/models/fretboard.dart';
import 'package:guitartuner/models/note_name.dart';
import 'package:guitartuner/models/scale.dart';
import 'package:guitartuner/models/scale_family.dart';
import 'package:guitartuner/models/scale_shape.dart';
import 'package:guitartuner/models/tuning_mode.dart';

NoteName noteNamed(String text) => NoteName.sharpRoots.firstWhere(
      (n) => n.text == text,
      orElse: () => NoteName.flatRoots.firstWhere((n) => n.text == text),
    );

Scale scaleOf(String root, ScaleMode mode) =>
    Scale(root: noteNamed(root), mode: mode);

ScaleMode major(int rotation) => ScaleMode(ScaleFamily.major, rotation);
ScaleMode pentatonic(int rotation) =>
    ScaleMode(ScaleFamily.pentatonic, rotation);
ScaleMode harmonic(int rotation) =>
    ScaleMode(ScaleFamily.harmonicMinor, rotation);
ScaleMode melodic(int rotation) =>
    ScaleMode(ScaleFamily.melodicMinor, rotation);

final ionian = major(0);
final dorian = major(1);
final phrygian = major(2);
final lydian = major(3);
final mixolydian = major(4);
final aeolian = major(5);
final locrian = major(6);

final majorPentatonic = pentatonic(0);
final minorPentatonic = pentatonic(4);

final harmonicMinor = harmonic(0);
final phrygianDominant = harmonic(4);
final melodicMinor = melodic(0);
final lydianDominant = melodic(3);
final altered = melodic(6);

void main() {
  group('modes are rotations of their parent', () {
    test('the major modes have the intervals they are taught with', () {
      expect(ionian.semitones, [0, 2, 4, 5, 7, 9, 11]);
      expect(dorian.semitones, [0, 2, 3, 5, 7, 9, 10]);
      expect(phrygian.semitones, [0, 1, 3, 5, 7, 8, 10]);
      expect(lydian.semitones, [0, 2, 4, 6, 7, 9, 11]);
      expect(mixolydian.semitones, [0, 2, 4, 5, 7, 9, 10]);
      expect(aeolian.semitones, [0, 2, 3, 5, 7, 8, 10]);
      expect(locrian.semitones, [0, 1, 3, 5, 6, 8, 10]);
    });

    test('the pentatonic modes are rotations of the major pentatonic', () {
      expect(majorPentatonic.semitones, [0, 2, 4, 7, 9]);
      expect(pentatonic(1).semitones, [0, 2, 5, 7, 10]);
      expect(pentatonic(2).semitones, [0, 3, 5, 8, 10]);
      expect(pentatonic(3).semitones, [0, 2, 5, 7, 9]);
      expect(minorPentatonic.semitones, [0, 3, 5, 7, 10]);
    });

    test('a pentatonic mode skips letters the way its parent does', () {
      // C major pentatonic is C D E G A: its fourth note is four letters up,
      // not three. Get this wrong and the scale spells an F sharp as a G flat.
      expect(majorPentatonic.letterSteps, [0, 1, 2, 4, 5]);
      expect(minorPentatonic.letterSteps, [0, 2, 3, 4, 6]);
    });

    test('shifting by a degree lands on the next mode', () {
      expect(dorian.shiftedBy(1), phrygian);
      expect(locrian.shiftedBy(1), ionian);
      expect(ionian.shiftedBy(5), aeolian);
      // Five degrees, not seven: a pentatonic wraps sooner.
      expect(minorPentatonic.shiftedBy(1), majorPentatonic);
    });
  });

  group('spelling', () {
    test('a major scale uses each letter once, in order', () {
      expect(scaleOf('C', ionian).spelling, 'C D E F G A B');
      expect(scaleOf('G', ionian).spelling, 'G A B C D E F#');
      // The case a pitch-class-only model gets wrong: F major has a B flat,
      // never an A sharp.
      expect(scaleOf('F', ionian).spelling, 'F G A Bb C D E');
      expect(scaleOf('Bb', ionian).spelling, 'Bb C D Eb F G A');
    });

    test('sharp keys keep their sharps, including the awkward ones', () {
      // F# major really does contain an E sharp.
      expect(scaleOf('F#', ionian).spelling, 'F# G# A# B C# D# E#');
    });

    test('modes are spelled from their own root', () {
      expect(scaleOf('D', dorian).spelling, 'D E F G A B C');
      expect(scaleOf('E', phrygian).spelling, 'E F G A B C D');
      expect(scaleOf('A', aeolian).spelling, 'A B C D E F G');
      expect(scaleOf('G', mixolydian).spelling, 'G A B C D E F');
    });

    test('pentatonics are spelled on the letters they actually use', () {
      expect(scaleOf('A', minorPentatonic).spelling, 'A C D E G');
      expect(scaleOf('E', minorPentatonic).spelling, 'E G A B D');
      expect(scaleOf('C', majorPentatonic).spelling, 'C D E G A');
      expect(scaleOf('A', majorPentatonic).spelling, 'A B C# E F#');
      expect(scaleOf('Eb', minorPentatonic).spelling, 'Eb Gb Ab Bb Db');
    });

    test('a mode names the scale it borrows its notes from', () {
      expect(scaleOf('D', dorian).parentNote, 'Same notes as C major');
      expect(scaleOf('A', aeolian).parentNote, 'Same notes as C major');
      expect(
        scaleOf('A', minorPentatonic).parentNote,
        'Same notes as C major pentatonic',
      );
      // A parent scale borrows from nothing and says nothing.
      expect(scaleOf('C', ionian).parentNote, isNull);
      expect(scaleOf('C', majorPentatonic).parentNote, isNull);
    });
  });

  group('interval names', () {
    test('a degree is named for its letter, not just its pitch', () {
      // Both are six semitones above the root. Only the spelling tells them
      // apart, and a scale screen that calls a Lydian 4th a flat 5th is
      // teaching something false.
      expect(scaleOf('C', lydian).degreeLabels, ['R', '2', '3', '#4', '5', '6', '7']);
      expect(
        scaleOf('C', locrian).degreeLabels,
        ['R', 'b2', 'b3', '4', 'b5', 'b6', 'b7'],
      );
      expect(scaleOf('C', ionian).degreeLabels, ['R', '2', '3', '4', '5', '6', '7']);
      expect(scaleOf('C', dorian).degreeLabels, ['R', '2', 'b3', '4', '5', '6', 'b7']);
    });

    test('pentatonics keep the interval numbers of the notes they kept', () {
      expect(scaleOf('A', minorPentatonic).degreeLabels, ['R', 'b3', '4', '5', 'b7']);
      expect(scaleOf('C', majorPentatonic).degreeLabels, ['R', '2', '3', '5', '6']);
    });

    test('degree lookup covers the scale and nothing else', () {
      final cMajor = scaleOf('C', ionian);

      expect(cMajor.degreeOf(60), 0); // C4
      expect(cMajor.degreeOf(64), 2); // E4
      expect(cMajor.degreeOf(67), 4); // G4
      expect(cMajor.degreeOf(61), -1); // C#4 is not in C major
      expect(cMajor.contains(72), isTrue); // octaves count

      // The notes a pentatonic leaves out really are left out.
      final aMinor = scaleOf('A', minorPentatonic);
      expect(aMinor.degreeCount, 5);
      expect(aMinor.contains(69), isTrue); // A
      expect(aMinor.contains(71), isFalse); // B
    });
  });

  group('highlight presets', () {
    test('the triad is the 1, 3 and 5 wherever they sit in the scale', () {
      final cMajor = scaleOf('C', ionian);
      expect(cMajor.triadDegrees, {0, 2, 4});

      // In minor pentatonic the fifth is the scale's fourth note.
      final aMinor = scaleOf('A', minorPentatonic);
      expect(aMinor.triadDegrees, {0, 1, 3});
      expect(
        aMinor.triadDegrees.map(aMinor.labelAt).toList(),
        ['R', 'b3', '5'],
      );

      final cMajorPent = scaleOf('C', majorPentatonic);
      expect(
        cMajorPent.triadDegrees.map(cMajorPent.labelAt).toList(),
        ['R', '3', '5'],
      );
    });

    test('a Lydian triad takes the 5th, not the sharp 4th', () {
      // The sharp 4th is a fourth. Selecting "1 3 5" must not light it up
      // just because it is six semitones from the root.
      final cLydian = scaleOf('C', lydian);
      expect(cLydian.triadDegrees.map(cLydian.labelAt).toList(), ['R', '3', '5']);

      // A Locrian flat 5th, on the other hand, is the fifth it has.
      final cLocrian = scaleOf('C', locrian);
      expect(
        cLocrian.triadDegrees.map(cLocrian.labelAt).toList(),
        ['R', 'b3', 'b5'],
      );
    });

    test('a scale with no seventh offers nothing extra beyond the triad', () {
      final cMajorPent = scaleOf('C', majorPentatonic);
      expect(cMajorPent.seventhDegrees, cMajorPent.triadDegrees);

      final aMinor = scaleOf('A', minorPentatonic);
      expect(
        aMinor.seventhDegrees.map(aMinor.labelAt).toList(),
        ['R', 'b3', '5', 'b7'],
      );
    });
  });

  group('harmonic and melodic minor', () {
    test('harmonic minor is natural minor with the 7th raised', () {
      expect(harmonicMinor.semitones, [0, 2, 3, 5, 7, 8, 11]);
      expect(aeolian.semitones, [0, 2, 3, 5, 7, 8, 10]);

      expect(scaleOf('A', harmonicMinor).spelling, 'A B C D E F G#');
      expect(
        scaleOf('A', harmonicMinor).degreeLabels,
        ['R', '2', 'b3', '4', '5', 'b6', '7'],
      );
    });

    test('melodic minor is a major scale with a flat 3rd', () {
      expect(melodicMinor.semitones, [0, 2, 3, 5, 7, 9, 11]);
      expect(scaleOf('C', melodicMinor).spelling, 'C D Eb F G A B');
      expect(
        scaleOf('C', melodicMinor).degreeLabels,
        ['R', '2', 'b3', '4', '5', '6', '7'],
      );
    });

    test('phrygian dominant is the 5th mode of harmonic minor', () {
      expect(phrygianDominant.semitones, [0, 1, 4, 5, 7, 8, 10]);
      expect(scaleOf('E', phrygianDominant).spelling, 'E F G# A B C D');
      // A major 3rd over a flat 2nd — the thing that makes it a dominant
      // rather than another flavour of Phrygian.
      expect(
        scaleOf('E', phrygianDominant).degreeLabels,
        ['R', 'b2', '3', '4', '5', 'b6', 'b7'],
      );
      expect(
        scaleOf('E', phrygianDominant).parentNote,
        'Same notes as A harmonic minor',
      );
    });

    test('the melodic minor modes jazz is written in', () {
      // Mixolydian with a sharp 4th.
      expect(
        scaleOf('C', lydianDominant).degreeLabels,
        ['R', '2', '3', '#4', '5', '6', 'b7'],
      );
      // Every tension flattened, spelled on seven letters all the same.
      expect(
        scaleOf('C', altered).degreeLabels,
        ['R', 'b2', 'b3', 'b4', 'b5', 'b6', 'b7'],
      );
    });

    test('the raised 7th is spelled, even when it needs a double sharp', () {
      // G# harmonic minor's seventh is an F double sharp: the scale uses
      // each letter once, and F# is already the... sixth letter's business.
      expect(scaleOf('G#', harmonicMinor).spelling, 'G# A# B C# D# E F##');
      expect(scaleOf('Ab', harmonicMinor).spelling, 'Ab Bb Cb Db Eb Fb G');
    });

    test('a seven-note minor still lays out three notes per string', () {
      expect(ScaleFamily.harmonicMinor.notesPerString, 3);
      expect(ScaleFamily.melodicMinor.notesPerString, 3);

      // Twenty frets, as the screen draws: a seven-note scale needs that
      // much neck for all seven positions to exist at all.
      final board = Fretboard.fromTuning(TuningMode.standard, fretCount: 20);

      for (final scale in [
        scaleOf('A', harmonicMinor),
        scaleOf('C', melodicMinor),
        scaleOf('E', phrygianDominant),
      ]) {
        final shapes = buildScaleShapes(board, scale);
        expect(shapes.length, 7, reason: scale.name);

        for (final shape in shapes) {
          expect(shape.notes.length, 18, reason: scale.name);
          // The augmented 2nd makes these wider than a major-scale shape,
          // but still a hand's worth of neck rather than a slide up it.
          expect(shape.maxFret - shape.minFret, lessThanOrEqualTo(6),
              reason: '${scale.name} shape ${shape.number}');
        }
      }
    });
  });

  group('the scales offered by name', () {
    test('each one is the mode it claims to be', () {
      ScaleMode modeNamed(String name) =>
          ScaleChoice.all.firstWhere((c) => c.name == name).mode;

      expect(modeNamed('Natural minor'), aeolian);
      expect(modeNamed('Harmonic minor'), harmonicMinor);
      expect(modeNamed('Phrygian dominant'), phrygianDominant);
      expect(modeNamed('Melodic minor'), melodicMinor);
      expect(modeNamed('Minor pentatonic'), minorPentatonic);
    });

    test('a named scale is found again from its mode', () {
      for (final choice in ScaleChoice.all) {
        expect(ScaleChoice.forMode(choice.mode), choice, reason: choice.name);
      }
    });

    test('a mode with no common name is left unnamed', () {
      // The picker shows its own label for these rather than pretending one
      // of the named entries is selected.
      expect(ScaleChoice.forMode(dorian), isNull);
      expect(ScaleChoice.forMode(harmonic(5)), isNull);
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
        board.openStringLabels(scaleOf('F', ionian)),
        ['E', 'A', 'D', 'G', 'B', 'E'],
      );
    });

    test('generated notes are all in the scale and on the neck', () {
      final board = Fretboard.fromTuning(TuningMode.standard, fretCount: 12);
      final scale = scaleOf('A', aeolian);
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

  group('positions', () {
    final board = Fretboard.fromTuning(TuningMode.standard, fretCount: 20);

    test('there is one per degree, each starting on that degree', () {
      final scale = scaleOf('C', ionian);
      final shapes = buildScaleShapes(board, scale);

      expect(shapes.length, 7);
      for (var i = 0; i < 7; i++) {
        expect(shapes[i].number, i + 1);
        expect(shapes[i].startNote, scale.noteAt(i));
        expect(shapes[i].notes.first.degree, i);
      }

      // Five degrees, five boxes.
      expect(buildScaleShapes(board, scaleOf('A', minorPentatonic)).length, 5);
    });

    test('each position names the mode it begins on', () {
      final shapes = buildScaleShapes(board, scaleOf('D', dorian));

      expect(shapes[0].subtitle, 'D Dorian');
      expect(shapes[1].subtitle, 'E Phrygian');
      expect(shapes[2].subtitle, 'F Lydian');
      expect(shapes[6].subtitle, 'C Ionian');

      final boxes = buildScaleShapes(board, scaleOf('A', minorPentatonic));
      expect(boxes[0].subtitle, 'A Minor Pentatonic');
      expect(boxes[1].subtitle, 'C Major Pentatonic');
    });

    test('a seven-note scale puts three notes on every string', () {
      final scale = scaleOf('G', mixolydian);

      for (final shape in buildScaleShapes(board, scale)) {
        expect(shape.notes.length, 18);
        for (var string = 0; string < 6; string++) {
          expect(shape.notes.where((n) => n.string == string).length, 3);
        }
      }
    });

    test('a pentatonic puts two notes on every string', () {
      final scale = scaleOf('A', minorPentatonic);

      for (final shape in buildScaleShapes(board, scale)) {
        expect(shape.notes.length, 12);
        for (var string = 0; string < 6; string++) {
          expect(shape.notes.where((n) => n.string == string).length, 2);
        }
      }
    });

    test('the five pentatonic boxes sit where they are taught', () {
      // The shape every guitarist learns first: A minor pentatonic box 1 at
      // the 5th fret, two notes a string, 5-8 / 5-7 / 5-7 / 5-7 / 5-8 / 5-8.
      final boxes = buildScaleShapes(board, scaleOf('A', minorPentatonic));
      final box1 = boxes.first;

      expect(box1.minFret, 5);
      expect(box1.maxFret, 8);
      expect(
        List<List<int>>.generate(
          6,
          (s) => box1.notes.where((n) => n.string == s).map((n) => n.fret).toList(),
        ),
        [
          [5, 8],
          [5, 7],
          [5, 7],
          [5, 7],
          [5, 8],
          [5, 8],
        ],
      );

      // And the set climbs the neck in order rather than each box dropping to
      // its own lowest octave.
      expect(boxes.map((b) => b.minFret).toList(), [5, 7, 9, 12, 14]);
      expect(
        buildScaleShapes(board, scaleOf('E', minorPentatonic))
            .map((b) => b.minFret)
            .toList(),
        [0, 2, 4, 7, 9],
      );
    });

    test('a position runs upward and stays inside a hand span', () {
      for (final family in ScaleFamily.all) {
        for (final mode in family.modes) {
          for (final root in NoteName.sharpRoots) {
            final scale = Scale(root: root, mode: mode);
            final shapes = buildScaleShapes(board, scale);

            expect(
              shapes.length,
              scale.degreeCount,
              reason: '${scale.name} is missing a position',
            );

            for (final shape in shapes) {
              expect(
                shape.maxFret - shape.minFret,
                lessThanOrEqualTo(7),
                reason: '${scale.name} ${shape.label} spans too far to hold',
              );
              expect(
                shape.roots,
                isNotEmpty,
                reason: '${scale.name} ${shape.label} has no root to anchor to',
              );

              for (var i = 1; i < shape.notes.length; i++) {
                expect(
                  shape.notes[i].midi,
                  greaterThan(shape.notes[i - 1].midi),
                  reason: '${scale.name} ${shape.label} must ascend',
                );
              }
              for (final note in shape.notes) {
                expect(scale.contains(note.midi), isTrue);
                expect(note.fret, inInclusiveRange(0, 20));
              }
            }
          }
        }
      }
    });

    test('positions work in an altered tuning', () {
      final dropD = Fretboard.fromTuning(TuningMode.dropD, fretCount: 20);
      final shapes = buildScaleShapes(dropD, scaleOf('D', dorian));

      expect(shapes.length, 7);
      for (final shape in shapes) {
        expect(shape.notes.length, 18);
        for (final note in shape.notes) {
          expect(note.fret, inInclusiveRange(0, 20));
          expect(dropD.midiAt(note.string, note.fret), note.midi);
        }
      }
    });
  });
}
