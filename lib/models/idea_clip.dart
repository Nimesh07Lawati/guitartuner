import 'dart:math';

import 'lens_direction.dart';

/// One captured fragment, and everything the app knows about how it was
/// played.
///
/// This is what the camera roll cannot hold: the tempo, the time signature,
/// the tuning and the key the idea was played in, alongside the clip itself.
/// It is persisted as one sidecar JSON per clip rather than as a row in a
/// central index, so a bad write costs one clip's tags instead of the whole
/// journal.
///
/// Note what is *not* here: a path. iOS moves an app's sandbox between
/// installs and updates, so an absolute path stored today can be wrong
/// tomorrow. Files are found by deriving their names from [id] against
/// whatever the documents directory happens to be right now — see
/// [videoFileName] and [sidecarFileName].
class IdeaClip {
  /// Bumped when a stored field changes meaning. Readers keep accepting
  /// older versions; [fromJson] fills anything an older sidecar lacks.
  static const int currentSchemaVersion = 1;

  /// `20261209_143052_a7f3` — date, time, and four random hex characters.
  ///
  /// Self-describing on purpose: it carries the capture date, so the library
  /// can be rebuilt from a bare directory listing if every sidecar is lost.
  final String id;

  final DateTime createdAt;
  final int durationMs;

  /// What the library calls it. Never empty — a take with no title typed
  /// gets [defaultTitleFor].
  final String title;

  final String notes;
  final int bpm;
  final int timeSignature;

  /// Whether the metronome was running for this take. False means the clip
  /// has no click in it and [beatOffsetsMs] is empty.
  final bool metronomeOn;

  /// Clicks counted in before the music was meant to start. One bar's worth,
  /// or zero when the metronome was off.
  final int countInBeats;

  /// Where the music is expected to begin, measured from the start of the
  /// clip. The count-in is left in the recording — hearing the tempo counted
  /// is useful — so this is what lets the library say "music starts at 0:02"
  /// and what a future trim would cut to.
  final int musicStartOffsetMs;

  /// Every click's offset from the start of the clip.
  ///
  /// Logged as the take runs rather than derived from [bpm] afterwards, so a
  /// tempo change or a stall mid-take is recorded as it actually happened.
  /// Nothing reads this yet; it is what makes mixing a clean click track
  /// into a finished clip a pure post-processing step later, with no
  /// re-recording and no migration.
  final List<int> beatOffsetsMs;

  /// The tuning's display name, e.g. 'Standard'. A name rather than the
  /// `TuningMode` itself, so a clip survives the app dropping or renaming a
  /// tuning.
  final String tuningMode;

  /// The key's root, e.g. 'A'. Null until somebody says what key it is in.
  final String? rootNote;

  /// The scale's name, e.g. 'minor'. Null alongside [rootNote].
  final String? scaleFamily;

  final List<String> tags;
  final bool isFavorite;
  final LensDirection lensDirection;
  final int schemaVersion;

  /// How much disk the clip's video takes.
  ///
  /// Measured at load time and deliberately *not* persisted — the sidecar
  /// would only go stale against the file next to it. Zero on a clip that
  /// has not been sized yet, which is why the library sizes everything as it
  /// loads rather than lazily.
  final int sizeBytes;

  const IdeaClip({
    required this.id,
    required this.createdAt,
    required this.durationMs,
    required this.title,
    this.notes = '',
    required this.bpm,
    required this.timeSignature,
    required this.metronomeOn,
    this.countInBeats = 0,
    this.musicStartOffsetMs = 0,
    this.beatOffsetsMs = const [],
    required this.tuningMode,
    this.rootNote,
    this.scaleFamily,
    this.tags = const [],
    this.isFavorite = false,
    this.lensDirection = LensDirection.back,
    this.schemaVersion = currentSchemaVersion,
    this.sizeBytes = 0,
  });

  String get videoFileName => 'idea_$id.mp4';
  String get sidecarFileName => 'idea_$id.json';

  Duration get duration => Duration(milliseconds: durationMs);
  Duration get musicStart => Duration(milliseconds: musicStartOffsetMs);

  /// 'A minor', 'A', or null when the key was never filled in.
  String? get keyLabel {
    final root = rootNote;
    if (root == null || root.isEmpty) return null;
    final family = scaleFamily;
    if (family == null || family.isEmpty) return root;
    return '$root $family';
  }

  /// The name the gallery copy is saved under.
  ///
  /// The gallery copy has no sidecar beside it, so the filename is the only
  /// metadata it will ever carry. That is the whole point of making it
  /// descriptive: a worst-case uninstall still leaves clips that can be told
  /// apart by eye.
  String get galleryFileName {
    final parts = <String>[
      'Idea',
      _dateStamp(createdAt),
      _timeStamp(createdAt),
      '${bpm}bpm',
      if (keyLabel != null) keyLabel!,
    ];
    return '${sanitizeForFileName(parts.join(' '))}.mp4';
  }

  /// What a take is called when nobody types a title.
  ///
  /// Date and time rather than 'Idea 7': a counter is wrong as soon as
  /// anything is deleted, and the date is what somebody scanning a list of
  /// fragments actually recognises.
  static String defaultTitleFor(DateTime when) =>
      'Idea ${_dateStamp(when)} ${_clockTime(when)}';

  /// Strips what no filesystem — or the Android MediaStore — will take, and
  /// collapses the runs of spaces that removing them leaves behind.
  static String sanitizeForFileName(String value) {
    final stripped = value
        .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return stripped.isEmpty ? 'Idea' : stripped;
  }

  static String _two(int value) => value.toString().padLeft(2, '0');

  static String _dateStamp(DateTime when) =>
      '${when.year}-${_two(when.month)}-${_two(when.day)}';

  /// '1430' — no separator, because this goes in a filename.
  static String _timeStamp(DateTime when) =>
      '${_two(when.hour)}${_two(when.minute)}';

  /// '14:30' — for reading, not for filenames.
  static String _clockTime(DateTime when) =>
      '${_two(when.hour)}:${_two(when.minute)}';

  IdeaClip copyWith({
    String? title,
    String? notes,
    String? tuningMode,
    String? rootNote,
    String? scaleFamily,
    bool clearKey = false,
    List<String>? tags,
    bool? isFavorite,
    int? durationMs,
    int? sizeBytes,
  }) {
    return IdeaClip(
      id: id,
      createdAt: createdAt,
      durationMs: durationMs ?? this.durationMs,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      bpm: bpm,
      timeSignature: timeSignature,
      metronomeOn: metronomeOn,
      countInBeats: countInBeats,
      musicStartOffsetMs: musicStartOffsetMs,
      beatOffsetsMs: beatOffsetsMs,
      tuningMode: tuningMode ?? this.tuningMode,
      rootNote: clearKey ? null : (rootNote ?? this.rootNote),
      scaleFamily: clearKey ? null : (scaleFamily ?? this.scaleFamily),
      tags: tags ?? this.tags,
      isFavorite: isFavorite ?? this.isFavorite,
      lensDirection: lensDirection,
      schemaVersion: schemaVersion,
      sizeBytes: sizeBytes ?? this.sizeBytes,
    );
  }

  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
    'id': id,
    'createdAt': createdAt.toIso8601String(),
    'durationMs': durationMs,
    'title': title,
    'notes': notes,
    'bpm': bpm,
    'timeSignature': timeSignature,
    'metronomeOn': metronomeOn,
    'countInBeats': countInBeats,
    'musicStartOffsetMs': musicStartOffsetMs,
    'beatOffsetsMs': beatOffsetsMs,
    'tuningMode': tuningMode,
    'rootNote': rootNote,
    'scaleFamily': scaleFamily,
    'tags': tags,
    'isFavorite': isFavorite,
    'lensDirection': lensDirection.storedName,
  };

  /// Rebuilds a clip from its sidecar.
  ///
  /// Every field is read defensively. A sidecar is a file on a phone that
  /// can be interrupted mid-write or hand-edited after an export, and one
  /// unreadable value must not take the clip — let alone the library — down
  /// with it. [id] and [createdAt] are the only two that cannot be guessed,
  /// and both are recoverable from the filename, so [fallbackId] and
  /// [fallbackCreatedAt] stand in when the JSON cannot supply them.
  static IdeaClip fromJson(
    Map<String, dynamic> json, {
    String? fallbackId,
    DateTime? fallbackCreatedAt,
  }) {
    final id = _asString(json['id']) ?? fallbackId;
    if (id == null) {
      throw const FormatException('sidecar has no id and none was supplied');
    }

    final createdAt =
        DateTime.tryParse(_asString(json['createdAt']) ?? '') ??
        fallbackCreatedAt ??
        idToDate(id) ??
        DateTime.now();

    return IdeaClip(
      id: id,
      createdAt: createdAt,
      durationMs: _asInt(json['durationMs']) ?? 0,
      title: _asString(json['title']) ?? defaultTitleFor(createdAt),
      notes: _asString(json['notes']) ?? '',
      bpm: _asInt(json['bpm']) ?? 120,
      timeSignature: _asInt(json['timeSignature']) ?? 4,
      metronomeOn: json['metronomeOn'] == true,
      countInBeats: _asInt(json['countInBeats']) ?? 0,
      musicStartOffsetMs: _asInt(json['musicStartOffsetMs']) ?? 0,
      beatOffsetsMs: _asIntList(json['beatOffsetsMs']),
      tuningMode: _asString(json['tuningMode']) ?? 'Standard',
      rootNote: _asString(json['rootNote']),
      scaleFamily: _asString(json['scaleFamily']),
      tags: _asStringList(json['tags']),
      isFavorite: json['isFavorite'] == true,
      lensDirection: LensDirection.fromStoredName(
        _asString(json['lensDirection']),
      ),
      schemaVersion: _asInt(json['schemaVersion']) ?? 1,
    );
  }

  /// Mints an id for a take started at [when].
  ///
  /// The date and time make it sortable and recoverable; the four hex
  /// characters keep two takes started in the same second apart, which is
  /// not far-fetched — a mis-tap on the record button does it.
  static String newId(DateTime when, {Random? random}) {
    final suffix = (random ?? Random())
        .nextInt(0x10000)
        .toRadixString(16)
        .padLeft(4, '0');
    return '${when.year}${_two(when.month)}${_two(when.day)}'
        '_${_two(when.hour)}${_two(when.minute)}${_two(when.second)}'
        '_$suffix';
  }

  /// Reads the capture date back out of an [id].
  ///
  /// This is what makes a clip whose sidecar is gone adoptable rather than
  /// just nameless — the date is in the filename, so a recovered clip still
  /// lands in the right place in the library's order.
  static DateTime? idToDate(String id) {
    final match = RegExp(r'^(\d{4})(\d{2})(\d{2})_(\d{2})(\d{2})(\d{2})')
        .firstMatch(id);
    if (match == null) return null;

    int part(int group) => int.parse(match.group(group)!);

    final year = part(1);
    final month = part(2);
    final day = part(3);
    final hour = part(4);
    final minute = part(5);
    final second = part(6);

    final parsed = DateTime(year, month, day, hour, minute, second);

    // DateTime does not reject an impossible date, it rolls it over: month
    // 13 quietly becomes January of the next year, and 30 February becomes
    // 2 March. A filename that was never one of ours must not come back as
    // a plausible-looking date a year out, so the only way to tell is to
    // check that what went in is what came out.
    final isReal =
        parsed.year == year &&
        parsed.month == month &&
        parsed.day == day &&
        parsed.hour == hour &&
        parsed.minute == minute &&
        parsed.second == second;

    return isReal ? parsed : null;
  }

  static String? _asString(Object? value) => value is String ? value : null;

  static int? _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.round();
    if (value is String) return int.tryParse(value);
    return null;
  }

  static List<int> _asIntList(Object? value) {
    if (value is! List) return const [];
    return [
      for (final entry in value)
        if (_asInt(entry) case final int parsed) parsed,
    ];
  }

  static List<String> _asStringList(Object? value) {
    if (value is! List) return const [];
    return [
      for (final entry in value)
        if (entry is String && entry.trim().isNotEmpty) entry.trim(),
    ];
  }
}
