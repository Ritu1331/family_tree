import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../utils/app_constants.dart';

/// Manages profile photos in app-private local storage.
///
/// Photos are stored as regular files on disk rather than BLOBs in SQLite.
class PhotoStorageService {
  PhotoStorageService({Directory? rootDirectoryOverride})
      : _rootDirectoryOverride = rootDirectoryOverride;

  final Directory? _rootDirectoryOverride;

  Future<Directory> getPhotosDirectory() async {
    final baseDir =
        _rootDirectoryOverride ?? await getApplicationDocumentsDirectory();
    final photosDir = Directory(
      p.join(baseDir.path, AppConstants.photoDirectoryName),
    );
    if (!await photosDir.exists()) {
      await photosDir.create(recursive: true);
    }
    return photosDir;
  }

  /// Copies [sourceFile] into app-managed photo storage for [memberId] and
  /// returns the saved absolute local file path.
  Future<String> saveMemberPhoto({
    required String memberId,
    required File sourceFile,
  }) async {
    final photosDir = await getPhotosDirectory();
    final ext = p.extension(sourceFile.path).toLowerCase();
    final safeExt = (ext == '.png' || ext == '.webp' || ext == '.jpeg' || ext == '.jpg')
        ? ext
        : '.jpg';
    final fileName = '${memberId}_${DateTime.now().millisecondsSinceEpoch}$safeExt';
    final destinationPath = p.join(photosDir.path, fileName);

    await deleteMemberPhotosByPrefix(memberId);
    final copied = await sourceFile.copy(destinationPath);
    return copied.path;
  }

  /// Writes raw image [bytes] into app-managed photo storage for [memberId].
  Future<String> savePhotoBytes({
    required String memberId,
    required List<int> bytes,
    String extension = '.jpg',
  }) async {
    final photosDir = await getPhotosDirectory();
    final lower = extension.toLowerCase();
    final safeExt =
        (lower == '.png' || lower == '.webp' || lower == '.jpeg' || lower == '.jpg')
            ? lower
            : '.jpg';
    final fileName = '${memberId}_${DateTime.now().millisecondsSinceEpoch}$safeExt';
    final destinationPath = p.join(photosDir.path, fileName);

    await deleteMemberPhotosByPrefix(memberId);
    final file = File(destinationPath);
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  /// Deletes a photo at [photoPath] if it exists inside app storage.
  Future<void> deletePhotoAtPath(String? photoPath) async {
    if (photoPath == null || photoPath.trim().isEmpty) return;
    final file = File(photoPath);
    if (await file.exists()) {
      await file.delete();
    }
  }

  /// Deletes any prior saved photos belonging to [memberId].
  Future<void> deleteMemberPhotosByPrefix(String memberId) async {
    final photosDir = await getPhotosDirectory();
    if (!await photosDir.exists()) return;

    await for (final entity in photosDir.list()) {
      if (entity is File) {
        final name = p.basename(entity.path);
        if (name.startsWith('${memberId}_') || name.startsWith('$memberId.')) {
          await entity.delete();
        }
      }
    }
  }

  /// Clears all locally stored member photos (used during Clear All Data or
  /// full backup replacement).
  Future<void> clearAllPhotos() async {
    final photosDir = await getPhotosDirectory();
    if (await photosDir.exists()) {
      await photosDir.delete(recursive: true);
    }
  }
}
