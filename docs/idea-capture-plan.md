# Idea Capture ("Riff Journal") — implementation plan

**Status:** Phases 1-4 built 2026-12-09 on branch `nimesh/idea-capture`.
Written 2026-12-09. Phase 5 (§9) is still untouched and still optional.

**Phase 0 (§4) has NOT been done — it needs real hardware.** The capture
screen subsumes the spike, so running "Record Idea" on an Android phone and
an iPhone answers all five of its questions. The acoustic bleed is still
unverified; everything else is built around it working.

Naming (§12.1) was settled as "Ideas": `Record Idea` / `My Ideas` on screen,
`IdeaClip` / `IdeaRepository` / `ideas/` in code. §12.2 was answered "write
Phases 1-3 straight through".

Read this file top to bottom before writing code. The "Decisions already made"
and "Rejected, do not revisit" sections exist so the design is not re-argued
from scratch; they were settled with the app's owner, who is a guitar player
and the user of this feature.

---

## 1. Why this feature exists

Guitar players writing original material do not finish a piece in one sitting.
They capture fragments — a riff, a turnaround, a chord voicing — over weeks and
slowly join them. Today that means the phone's stock camera app, which is a
hassle for this purpose:

- nothing records the tempo the idea was played at, so a clip comes back and the
  groove has to be guessed at,
- no metronome in the recording,
- clips are buried among hundreds of unrelated photos with no titles or tags,
- no way to group the fragments that belong to the same song.

This app already owns the context that is missing — tempo, time signature,
tuning, key/scale. Capturing inside the app means a clip is saved *with* that
context instead of becoming one more unlabelled video in a camera roll.

So the feature is: a record screen with the camera preview and the existing
metronome, one tap to capture, and an in-app library where clips carry BPM, time
signature, tuning, optional key, a title and notes — searchable, and eventually
groupable into songs.

---

## 2. Decisions already made

| Decision | Rationale |
| --- | --- |
| **Click reaches the recording by acoustic bleed** — the metronome plays on the speaker and the camera's mic picks it up along with the guitar | Zero cost, and good enough for scratch idea capture. Clean click mixing stays a later, optional add-on |
| **Log every beat's timestamp during capture anyway** | Makes the clean-click-track feature (§8.2) a pure post-processing step later, with no re-recording and no data migration |
| **No audio-only capture mode** | Explicitly not wanted |
| **Clips stored app-private, with an "also save to gallery" copy ON by default** | App-private keeps the camera roll uncluttered (the whole point); the gallery copy is what survives an uninstall or a lost phone |
| **Gallery copies go to their own album** — Android `Movies/Guitar Tools/`, iOS a "Guitar Tools" album | Durable and backed up without being dumped among the user's photos |
| **Gallery copy's filename carries the context** — `Idea 2026-12-09 1430 120bpm Am.mp4` | The gallery copy has no sidecar metadata; a descriptive filename means even a worst-case uninstall leaves clips that can be told apart |
| **Metadata lives in one sidecar JSON per clip**, not a central index | A bad write loses one clip's tags, not the whole journal; orphan recovery is trivial; a clip is self-contained for export |
| **Default capture quality `ResolutionPreset.high` (720p)** | ~60 MB/min, plenty for a reference clip. 1080p is ~125 MB/min, 480p ~25 MB/min — offer as a setting |
| **Everything local** — no network, no account, no cloud | Also the privacy answer for the stores |

---

## 3. Rejected, do not revisit

- **Mixing the click in during capture, or a DIY mic-capture + mix + mux
  pipeline.** Large, needs native code, and unnecessary for idea capture.
- **A single central `ideas/index.json`.** Considered and dropped in favour of
  per-clip sidecars (see table above).
- **Video thumbnails in V1.** The maintained-plugin situation for Flutter video
  thumbnails is shaky, and a stylized card (big BPM + key + date + duration in
  the app's gradient language) reads better at a glance than a dark blur of a
  bedroom. Revisit in Phase 4 only if a plugin proves healthy.
- **A pre-flight free-disk-space check.** The Flutter plugins that report free
  space are unmaintained and it would otherwise mean a platform channel. Handle
  the record/write failure cleanly instead ("storage full — the take was stopped
  and saved up to here") and keep a soft duration cap.
- **"Import from gallery" on reinstall.** Real work (file picker, parsing,
  de-duplication) for a rare event. Out of V1; add only if a phone migration
  actually happens.

---

## 4. Phase 0 — spike first (go/no-go)

**Do this before any of the phases below. Everything depends on the result.**

Throwaway branch, bare screen: camera preview + record button + the existing
metronome running. On a real Android device **and** a real iPhone, confirm:

1. video records and stops cleanly,
2. the click is audible while recording,
3. the click is actually present in the recorded audio,
4. nothing crashes on stop,
5. how loud the bleed is against a strummed acoustic (is it usable?).

Known risks:

- **iOS is the real risk.** `camera` (AVCaptureMovieFileOutput) and
  `audioplayers` both configure `AVAudioSession`, and whoever sets the category
  last wins. Likely failure modes are "click is silent" or "recording has no
  audio". Wants `playAndRecord` + `defaultToSpeaker` + `mixWithOthers`, possibly
  set manually rather than left to the plugins.
- **Android** should be fine: `AudioPlayer.global.setAudioContext` in
  `lib/utils/audio_service.dart` already sets `audioFocus: none`, which is what
  we want here. Verify the click is not suppressed by the capture path's echo
  cancellation.
- **Two mic consumers at once is a hard failure.** The tuner's mic stream must
  be released before the recorder opens the camera. `GuitarTunerController`
  stops the mic only in `dispose()` (`lib/view/screens/tuner_screen/guitar_tuner_controller.dart`),
  which navigation triggers — expected to be fine, but check deliberately.

If the bleed turns out unusable, stop and reconsider with the owner rather than
silently escalating to the ffmpeg approach.

---

## 5. Phase 1 — extract a reusable metronome engine (no behaviour change)

`MetronomeController` in
`lib/view/screens/metronome_screen/metronome_controller.dart` currently owns the
clock, `BeatGrid`, the beat `Timer`, `MetronomeAudioService`, and the
bpm/time-signature state in one `ChangeNotifier`. The recorder needs the same
machinery.

- Move the engine into `lib/utils/metronome_engine.dart`: stopwatch + `BeatGrid`
  + timer arming + audio service + bpm/timeSignature + start/stop.
- Add an `onBeat` hook — `void Function(int positionInBar, Duration elapsed)`,
  or a beat stream — so the recorder can log beat timestamps and drive its own
  beat indicator.
- `MetronomeController` becomes a thin wrapper that composes the engine and
  keeps its current public surface (`bpm`, `timeSignature`, `isPlaying`,
  `currentBeat`, `isAudioLoaded`, `beatInterval`, `incrementBpm`,
  `decrementBpm`, `setTimeSignature`, `start`, `stop`) so
  `metronome_view.dart` and `lib/view/widgets/metronome_page_widget/*` need no
  changes.
- Keep `BeatGrid` public and keep its doc comments — they record hard-won
  timing decisions (absolute grid, stall re-anchoring, no catch-up bursts).
- `test/beat_grid_test.dart` must stay green; an import-path update is the most
  it should need.
- `currentBeat` is deliberately a separate `ValueNotifier` so a beat does not
  rebuild the whole screen. Preserve that split in the recorder too — the camera
  preview must not rebuild several times a second.
- Engine `initialize()` carries a ~400 ms warm-up (`_primeLoadDelay` +
  `_primePlayDelay` in `lib/utils/audio_service.dart`). The recorder screen must
  warm up **on screen open**, never on the record tap.

---

## 6. Phase 2 — capture screen

New: `lib/view/screens/capture_screen/capture_view.dart` and
`capture_controller.dart`. Follow the existing house pattern — a
`ChangeNotifier` controller constructed in the `State`, disposed in
`dispose()`, with the view wrapped in `AnimatedBuilder` (see
`metronome_screen/metronome_view.dart`).

UI:

- Full-bleed camera preview, dark UI consistent with the rest of the app.
- Front/back camera toggle, **disabled while recording** (cannot switch
  mid-take), tap-to-focus.
- Metronome strip: BPM ±, time signature, on/off, beat dot. Reuse
  `lib/view/widgets/metronome_page_widget/bpm_controllers.dart`.
- Elapsed timer; soft warning at a configurable max length.

Behaviour:

- **Count-in:** start the camera recording *first* (it has 100–500 ms of startup
  latency), **then** play one bar of clicks, and store `musicStartOffsetMs`. The
  lead-in stays in the clip — hearing the tempo count in is useful — but the
  library can show "music starts at 0:02" and a future trim can drop it.
- **Beat log:** on every beat, append its offset relative to recording start
  (from the engine's stopwatch) to `beatOffsetsMs`. Log rather than derive from
  BPM, so a mid-take tempo change is still captured correctly.
- **On stop:** `stopVideoRecording()` returns an `XFile` in the OS cache/temp
  dir, which is **not safe to keep** — the OS can evict it. Move it into
  `ideas/`, write the sidecar, and only then tell the UI the clip exists. If the
  move fails, keep the temp file and surface an error rather than losing the
  take.
- **Lifecycle:** backgrounding, an incoming call, or a `CameraException`
  mid-take must stop and save what exists rather than lose it. Lock capture
  orientation for the duration of a take (landscape matters for guitar). Hold a
  wakelock while recording.
- Handle headphones being plugged or unplugged mid-take (with the bleed
  approach, headphones mean no click in the clip — worth a one-time notice).

---

## 7. Phase 3 — idea library

New: `lib/view/screens/ideas_screen/`, `lib/models/idea_clip.dart`,
`lib/utils/idea_repository.dart`.

### Storage layout

`getApplicationDocumentsDirectory()/ideas/` via `path_provider`:

- Android: `/data/user/0/com.nimesh.guitartuner/app_flutter/ideas/`
- iOS: `<sandbox>/Documents/ideas/`

App-private, so no storage permission is needed on any Android version and the
clips never appear in the camera roll.

```
ideas/idea_20261209_143052_a7f3.mp4
ideas/idea_20261209_143052_a7f3.json
```

Filenames are self-describing so the library can be rebuilt from the directory
alone if metadata is ever lost.

### `IdeaClip`

`id, createdAt, durationMs, title, notes, bpm, timeSignature, metronomeOn,
countInBeats, musicStartOffsetMs, beatOffsetsMs, tuningMode, rootNote?,
scaleFamily?, tags, isFavorite, lensDirection, schemaVersion`

Sidecar writes are atomic (temp file + rename). Everything goes through an
`IdeaRepository` interface so a later move to `sqflite` touches one file. Load
cost on library open is one directory listing plus N small reads, cached in
memory after — fine into the thousands.

### Screens

- **Library:** grid/list of stylized cards (BPM + key + date + duration), search
  over title/notes/tags, filter chips (favorites, BPM range, key), sort by date
  and by size, and total storage used.
- **Detail:** `video_player` playback with minimal custom controls matching the
  app's dark UI; editable title/notes/tags; favorite; delete (removes mp4 +
  sidecar + any thumbnail, behind a confirm dialog — no trash in V1); share via
  `share_plus`; export to gallery.

### Durability (build in this phase, not later)

App-private storage is wiped on uninstall, and this is a journal meant to
accumulate for years — so this is not deferrable:

- **"Also save to gallery" toggle, ON by default** (`gal`), explained in a
  first-run line. Media in the shared photo/video library survives uninstall on
  both platforms.
- **"Export all"** — writes clips *and* sidecars out, so the full journal can
  move to a new phone.
- iOS `Documents/` is included in iCloud backup, so ideas survive a lost phone
  by default. That bloats backups; the directory can be marked excluded later if
  the owner prefers.
- **Android: exclude `ideas/` from Auto Backup** (`data_extraction_rules.xml` /
  `full_backup_content`). Auto Backup caps at 25 MB per app and video would make
  the app's backup fail outright.
- A reinstall will **not** re-adopt gallery copies into the library — that is
  the rejected "Import from gallery" feature. Say so in the UI if it comes up.

### Startup reconciliation

- `.mp4` with no sidecar (app killed mid-take) → adopt with defaults, deriving
  the date from the filename.
- Sidecar whose `.mp4` is gone → prune.

### Entry points

`lib/view/screens/home_screen.dart` is a centered `Column` of four 200×60
buttons. A fifth will overflow on small phones — and a recent commit
("fix: managable ui for the scale visualizer") shows density is already a known
problem. Convert home to a scrollable 2×2 card grid in this phase, then add
"Record Idea" and "My Ideas".

---

## 8. Phase 4 — polish and shipping

- Camera permission flow. Reuse the `MicAccess` pattern in
  `lib/models/mic_access.dart` — pending / granted / denied / blocked, with the
  blocked case routing to system settings.
- Empty and first-run states.
- Video thumbnails, *only* if a maintained plugin proves out (see §3).
- **Android** `android/app/src/main/AndroidManifest.xml`: add
  `android.permission.CAMERA` and
  `<uses-feature android:name="android.hardware.camera" android:required="false"/>`.
  `RECORD_AUDIO` and `MODIFY_AUDIO_SETTINGS` are already present.
- **iOS** `ios/Runner/Info.plist`: add `NSCameraUsageDescription`; add
  `NSPhotoLibraryAddUsageDescription` for the gallery copy; and **rewrite
  `NSMicrophoneUsageDescription`** — it currently reads "This app uses the
  microphone to detect guitar pitch for accurate tuning", which no longer covers
  recording and is an App Store review risk. `ios/Podfile` may need
  `platform :ios, '15.0'` uncommented.
- **Store metadata.** The app is live (`version: 1.0.0+5`, release signing
  configured in `android/app/build.gradle`). Camera plus video storage means
  Play Console Data Safety and App Store privacy answers both need updating, as
  does `privacy-policy.html` in the repo root.

---

## 9. Phase 5 — optional, ordered by value to the vision

1. **Collections / "Songs"** — group clips into an ordered project with notes.
   This is the "slowly connect everything" half of the vision and is arguably
   the most valuable item here.
2. **Clean click track** — a post-processing toggle that mixes `click.wav` into
   the clip's audio at the logged `beatOffsetsMs`, keeping the original. Needs
   ffmpeg; note upstream `ffmpeg_kit_flutter` is retired, so it would mean the
   community fork and roughly +10–20 MB of app size. Only worth it if the owner
   starts recording with headphones.
3. **Auto-tag key** — carry the current root/scale from the Scale Visualizer
   into new clips.
4. **Play-along** — replay a clip with the metronome running at its stored BPM.

---

## 10. Dependencies to add

Phase 2: `camera`, `path_provider`, `wakelock_plus`.
Phase 3: `video_player`, `share_plus`, `gal`.
Phase 4: a video-thumbnail package, only if one proves healthy.
Phase 5: an ffmpeg fork, for the clean click track only.

`permission_handler` and `audioplayers` are already in `pubspec.yaml`.

---

## 11. Testing

The camera is not unit-testable, so put it behind a `CaptureSession` interface
with a fake. This matches the existing `test/` suite's style (see
`test/beat_grid_test.dart`, which tests scheduling arithmetic with no clock and
no audio device).

- Beat-offset log math: recording-relative offsets, across mid-take BPM changes
  and stalls.
- `IdeaRepository`: sidecar JSON round-trip, atomic write, orphan adoption,
  pruning of sidecars whose video is gone.
- Title and filename generation, including the descriptive gallery filename.
- Search and filter logic.
- Widget tests for the library against a fake repository, including the empty
  state.

---

## 12. Open questions for the owner

1. Feature naming — "Record Idea" / "Riff Journal" / "Ideas". Sets screen
   titles and directory names. Not yet decided.
2. Whether the Phase 0 spike should be built and reported on first, or whether
   Phases 1–2 should be written straight through assuming the bleed works.

---

## 13. What the build changed about this plan

Added after the fact. The plan was followed as written except where noted.

- **§8's iOS plist list was incomplete.** `gal` needs
  `NSPhotoLibraryUsageDescription` as well as the Add variant, because
  saving into a named *album* (not just the library) requires it. Android
  needs `WRITE_EXTERNAL_STORAGE` capped at `maxSdkVersion="29"` plus
  `requestLegacyExternalStorage` for the same reason, on API 29.
- **Two Android manifest merge conflicts**, neither predictable from the
  plan. The camera plugin declares `WRITE_EXTERNAL_STORAGE` capped at 28, so
  ours needs `tools:replace`; and it declares
  `<uses-feature android:name="android.hardware.camera.any"/>` with no
  `required`, which defaults to true and silently undoes §8's
  `required="false"`. Both are fixed in `AndroidManifest.xml` with comments.
- **The Auto Backup exclusion path is `app_flutter/ideas` under the `root`
  domain**, not `ideas/` under `file`. `getApplicationDocumentsDirectory()`
  is `Context.getDir("flutter")`, which Android puts at
  `<dataDir>/app_flutter` — a sibling of `files/`, not a child. The `file`
  domain would have silently excluded nothing. Device-to-device transfer is
  deliberately left *included*: it has no 25 MB cap, and it is the easiest
  way to move a journal to a new phone.
- **`INTERNET` appears in the merged debug manifest only** (Flutter's own
  dev connection), so the release build has no network permission and §2's
  "everything local" privacy answer holds. `ACCESS_NETWORK_STATE` and
  `WAKE_LOCK` do reach release, both from `video_player`'s ExoPlayer
  dependency, and `READ_EXTERNAL_STORAGE` from `share_plus`.
- **§6's "headphones mid-take" is a standing hint, not live detection.**
  Detecting a headphone change needs a plugin none of §10's dependencies
  provide. Instead the metronome strip says the click is recorded through
  the mic whenever the click is armed, which covers the same ground without
  a dependency or a dialog to dismiss.
- **No tuning picker on the capture screen.** §7 stores `tuningMode`, but
  the capture UI in §6 has no control for it and nothing shares the tuner's
  current mode, so a take is filed as `Standard` and the tuning is editable
  on the detail screen. §9.3 (carrying the key over from the Scale
  Visualizer) would be the place to fix this properly for both fields.
- **Home became a 2x2 grid sized by extent, not by aspect ratio.** An aspect
  ratio ties card height to card width, and on a 320dp phone that produced
  105dp-tall cards whose text overflowed — the same density failure §7 was
  trying to avoid. `mainAxisExtent` is width-independent.
- **The system permission dialog must not be treated as the app being
  backgrounded.** On the very first grant it goes up while `open()` is still
  awaiting the answer, so `access` is still `pending` when the dialog's
  backgrounding fires `paused` and its dismissal fires `resumed`. The resume
  went and checked permissions itself, found them granted, and opened the
  camera — then the original request returned and opened it again. Since
  each open releases the camera before claiming it, the second tore down the
  first, which showed up as "the camera is not available" over a black
  preview, on the first grant only. Fixed with two independent guards, both
  verified to fail the suite when removed: `handleLifecycle` ignores
  everything while a prompt is up, and `_openCamera` is single-flight.
  `CaptureController` takes an `AccessProbe` so this sequence is testable;
  it is not reproducible against the real permission plugin.

- **Switching lenses must reuse the open `CameraController`, via
  `setDescription`.** The first attempt built a second controller and
  initialised it before disposing the first, which left two capture sessions
  contending for the camera; the new lens came up with no frames, so the
  front camera was a black rectangle. `setDescription` is the plugin's own
  switch path and closes the platform camera before opening the other lens.
  Do not "simplify" this back into constructing a new controller.
  Separately, the plugin keeps reporting `value.isInitialized == true`
  throughout the switch, so `CaptureController` tracks `isSwitchingLens`
  itself and hides the preview — otherwise the screen draws a texture that
  has already been destroyed.

- **`privacy-policy.html` was rewritten, not appended to.** It previously
  claimed the app "does not record, save, upload, or share any audio", which
  the capture feature makes false — the §8 App Store review risk. It now
  separates the tuner's on-device pitch analysis from idea capture, and
  covers the camera, what the sidecar stores, the gallery copy outliving both
  deletion and uninstall, and the Android/iOS backup difference. The Play
  Data Safety and App Store privacy answers are still outstanding, and the
  contact address in the policy is still an `example.com` placeholder.

- **"Export all" is a share sheet, not a file write.** §7 asks for clips and
  sidecars to be written out; with no file-picker dependency, handing both
  halves to the share sheet is the route off the device.
