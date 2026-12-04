/// A note written the way it would appear on a stave: a letter plus an
/// accidental, rather than a bare pitch class.
///
/// The distinction matters for a scale visualiser. F major and E# major
/// contain the same keys on a piano, but "F major has a B flat" and "F major
/// has an A sharp" are not equally true — a major scale uses each letter
/// once, in order. Storing only the pitch class would throw that away and
/// leave the fretboard labelled with whatever accidental we happened to
/// prefer, which is how you end up showing a C major scale as B#-D-E...
class NoteName {
  /// 0 = C, 1 = D, ... 6 = B. The letter cycle, not a semitone count.
  final int letter;

  /// Semitones away from the natural letter: -2 to +2.
  final int accidental;

  const NoteName(this.letter, this.accidental);

  static const List<String> _letters = ['C', 'D', 'E', 'F', 'G', 'A', 'B'];

  /// Semitones above C for each natural letter.
  static const List<int> letterSemitones = [0, 2, 4, 5, 7, 9, 11];

  /// 0-11, where 0 is C.
  int get pitchClass => (letterSemitones[letter] + accidental + 24) % 12;

  String get text => '${_letters[letter]}$_accidentalText';

  /// Accidentals are written 'b' and '#' rather than with the typographic
  /// ♭ and ♯.
  ///
  /// Not a style choice: Roboto, the default font on Android, has no glyph
  /// for either musical sign, so on a lot of phones they would come out as
  /// empty boxes. It also matches how the tunings are already written
  /// elsewhere in the app ('Eb Ab Db Gb Bb Eb').
  String get _accidentalText {
    switch (accidental) {
      case -2:
        return 'bb';
      case -1:
        return 'b';
      case 0:
        return '';
      case 1:
        return '#';
      case 2:
        return '##';
      default:
        // Nothing we generate reaches a triple accidental, but a scale built
        // from an unexpected root should still render something readable
        // instead of silently dropping the accidental.
        final symbol = accidental < 0 ? 'b' : '#';
        return symbol * accidental.abs();
    }
  }

  /// Spells the note [steps] letters above this one so that it sounds at
  /// [targetPitchClass].
  ///
  /// This is what keeps a scale's spelling honest: the caller says "the third
  /// letter up from F must sound as a B flat" and the accidental falls out of
  /// the arithmetic rather than being chosen from a table.
  NoteName spell(int steps, int targetPitchClass) {
    final nextLetter = (letter + steps) % 7;
    final natural = letterSemitones[nextLetter];

    // Centred on zero so a note a semitone below its natural letter comes
    // back as a flat rather than as eleven sharps.
    final offset = ((targetPitchClass - natural + 18) % 12) - 6;

    return NoteName(nextLetter, offset);
  }

  /// The twelve roots spelled with sharps, C through B.
  static const List<NoteName> sharpRoots = [
    NoteName(0, 0), // C
    NoteName(0, 1), // C#
    NoteName(1, 0), // D
    NoteName(1, 1), // D#
    NoteName(2, 0), // E
    NoteName(3, 0), // F
    NoteName(3, 1), // F#
    NoteName(4, 0), // G
    NoteName(4, 1), // G#
    NoteName(5, 0), // A
    NoteName(5, 1), // A#
    NoteName(6, 0), // B
  ];

  /// The same twelve pitches spelled with flats. Indexed by pitch class, so
  /// `flatRoots[1]` is D flat rather than C sharp.
  static const List<NoteName> flatRoots = [
    NoteName(0, 0), // C
    NoteName(1, -1), // Db
    NoteName(1, 0), // D
    NoteName(2, -1), // Eb
    NoteName(2, 0), // E
    NoteName(3, 0), // F
    NoteName(4, -1), // Gb
    NoteName(4, 0), // G
    NoteName(5, -1), // Ab
    NoteName(5, 0), // A
    NoteName(6, -1), // Bb
    NoteName(6, 0), // B
  ];

  /// How the twelve roots are offered in the picker: the conventional
  /// spelling for each, which is sharps for F# and flats for the rest of the
  /// black keys. [preferSharps] flips that for players who think in sharps.
  static List<NoteName> rootChoices({required bool preferSharps}) {
    return List<NoteName>.generate(12, (pc) {
      final table = preferSharps ? sharpRoots : flatRoots;
      return table[pc];
    });
  }

  @override
  bool operator ==(Object other) =>
      other is NoteName &&
      other.letter == letter &&
      other.accidental == accidental;

  @override
  int get hashCode => Object.hash(letter, accidental);

  @override
  String toString() => text;
}
