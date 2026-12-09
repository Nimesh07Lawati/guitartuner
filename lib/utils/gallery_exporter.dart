import 'dart:io';

import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';

import '../models/idea_clip.dart';

/// Puts a copy of a clip in the phone's photo library.
///
/// The library itself is app-private, which is the point — the camera roll
/// stays uncluttered. The cost of that is that app-private storage is wiped
/// on uninstall, and this journal is meant to accumulate for years. So a
/// copy goes to the shared photo library, which survives an uninstall and a
/// lost phone, in its own album so it is still not dumped among the user's
/// photos.
///
/// Separate from `IdeaRepository` so the repository stays pure filesystem
/// work that a test can drive against a temporary directory.
class GalleryExporter {
  /// `Movies/Guitar Tools/` on Android, a "Guitar Tools" album on iOS.
  static const String albumName = 'Guitar Tools';

  const GalleryExporter();

  /// Whether the photo library will take a clip without prompting.
  Future<bool> hasPermission() => Gal.hasPermission(toAlbum: true);

  Future<bool> requestPermission() => Gal.requestPermission(toAlbum: true);

  /// Saves [clip]'s video to the album under its descriptive name.
  ///
  /// The name is the work here. A gallery copy has no sidecar beside it, so
  /// its filename is the only metadata it will ever carry — and the
  /// MediaStore and the Photos library both name the saved item after the
  /// file they were handed, not after anything we can pass separately.
  /// Hence the copy through a temporary file: the stored clip is named
  /// `idea_<id>.mp4`, which tells a human nothing.
  ///
  /// Throws [GalException] if the library refuses it.
  Future<void> export(IdeaClip clip, File video) async {
    final staging = Directory(
      '${(await getTemporaryDirectory()).path}/idea_gallery',
    );
    await staging.create(recursive: true);

    final named = File('${staging.path}/${clip.galleryFileName}');

    try {
      await video.copy(named.path);
      await Gal.putVideo(named.path, album: albumName);
    } finally {
      try {
        await named.delete();
      } on FileSystemException {
        // The staging copy is in the OS cache; the OS will reclaim it.
      }
    }
  }
}
