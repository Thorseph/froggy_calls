import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;

import '../../core/storage/app_storage_paths.dart';
import '../database/app_database.dart';

const Set<String> kSupportedPhotoExtensions = {'jpg', 'jpeg', 'png', 'webp'};
const Set<String> kSupportedReferenceAudioExtensions = {
  'wav',
  'mp3',
  'flac',
  'ogg',
};

class UnsupportedMediaFormatException implements Exception {
  const UnsupportedMediaFormatException(this.extension, this.mediaKind);

  final String extension;
  final String mediaKind;

  @override
  String toString() =>
      'UnsupportedMediaFormatException: ".$extension" is not a supported '
      '$mediaKind format.';
}

/// Manages local photos and exemplar call audio inside `%LOCALAPPDATA%\FroggyCalls\media\`
/// and creates portable `.zip` workspace backups.
class MediaStore {
  const MediaStore(this._paths);

  final AppStoragePaths _paths;

  /// Copies a local photo into `media/photos/<speciesUuid>_photo.<ext>` and
  /// returns its relative POSIX path for SQLite storage.
  Future<String> importPhotoFile(
    File sourceFile, {
    required String speciesUuid,
  }) async {
    final ext = _validatedExtension(
      sourceFile.path,
      allowed: kSupportedPhotoExtensions,
      mediaKind: 'photo',
    );
    final relPath = 'photos/${_sanitizeId(speciesUuid)}_photo.$ext';
    await _copyToRelativePath(sourceFile, relPath);
    return relPath;
  }

  /// Copies a local exemplar audio clip into
  /// `media/reference_audio/<speciesUuid>_call.<ext>` and returns its relative path.
  Future<String> importReferenceAudioFile(
    File sourceFile, {
    required String speciesUuid,
  }) async {
    final ext = _validatedExtension(
      sourceFile.path,
      allowed: kSupportedReferenceAudioExtensions,
      mediaKind: 'reference audio',
    );
    final relPath = 'reference_audio/${_sanitizeId(speciesUuid)}_call.$ext';
    await _copyToRelativePath(sourceFile, relPath);
    return relPath;
  }

  /// Copies a local audio sample into
  /// `media/reference_audio/<speciesUuid>_<sampleUuid>.<ext>` so a species
  /// can build a multi-clip audio library without overwriting previous clips.
  Future<String> importSpeciesAudioSample(
    File sourceFile, {
    required String speciesUuid,
    required String sampleUuid,
  }) async {
    final ext = _validatedExtension(
      sourceFile.path,
      allowed: kSupportedReferenceAudioExtensions,
      mediaKind: 'reference audio',
    );
    final relPath =
        'reference_audio/${_sanitizeId(speciesUuid)}_${_sanitizeId(sampleUuid)}.$ext';
    await _copyToRelativePath(sourceFile, relPath);
    return relPath;
  }

  /// Copies an imported field recording into
  /// `media/recordings/<recordingUuid>.<ext>` so the recording persists locally
  /// inside Froggy Calls even if the user moves or deletes the original file.
  Future<File> importLibraryRecordingFile(
    File sourceFile, {
    required String recordingUuid,
  }) async {
    final ext = _validatedExtension(
      sourceFile.path,
      allowed: kSupportedReferenceAudioExtensions,
      mediaKind: 'library recording',
    );
    final relPath = 'recordings/${_sanitizeId(recordingUuid)}.$ext';
    await _copyToRelativePath(sourceFile, relPath);
    return _paths.resolveSafeMediaPath(relPath);
  }

  /// Deletes a managed recording audio file if (and only if) [filePath] lies
  /// inside `media/recordings/`. External paths from pre-v1.1.2 imports are
  /// left untouched on disk.
  Future<void> deleteManagedRecordingFileIfOwned(String filePath) async {
    try {
      final managedRecordingsDir = p.normalize(
        p.join(_paths.mediaDir.absolute.path, 'recordings'),
      );
      final targetPath = p.normalize(File(filePath).absolute.path);
      if (!p.isWithin(managedRecordingsDir, targetPath)) return;
      final file = File(targetPath);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Best-effort cleanup; ignore missing or locked files on Windows.
    }
  }

  /// Writes raw media bytes (for example from a `.frogpack.zip` archive or a
  /// clipped audio segment) to a validated relative path inside `media/`.
  Future<File> saveMediaBytes({
    required String relativePath,
    required List<int> bytes,
  }) async {
    final destFile = _paths.resolveSafeMediaPath(relativePath);
    await destFile.parent.create(recursive: true);
    return destFile.writeAsBytes(bytes, flush: true);
  }

  /// Resolves a SQLite relative path safely into [AppStoragePaths.mediaDir].
  File resolveFile(String relativePath) =>
      _paths.resolveSafeMediaPath(relativePath);

  /// Safely archives `froggy_calls.sqlite` and all files in `media/` into
  /// [destinationZip] on a background Dart Isolate (`FR-16`).
  Future<File> exportWorkspaceBackupZip(
    File destinationZip,
    AppDatabase db,
  ) async {
    // Checkpoint WAL pages into the main SQLite file so the backup is complete.
    try {
      await db.customStatement('PRAGMA wal_checkpoint(TRUNCATE)');
    } catch (_) {
      // In-memory or non-WAL test DBs ignore checkpoint pragmas gracefully.
    }

    final dbPath = _paths.databaseFile.path;
    final mediaDirPath = _paths.mediaDir.path;
    final destPath = destinationZip.path;

    await destinationZip.parent.create(recursive: true);

    await Isolate.run(() {
      final encoder = ZipFileEncoder();
      encoder.create(destPath);
      try {
        final dbFile = File(dbPath);
        if (dbFile.existsSync()) {
          encoder.addFileSync(dbFile, AppStoragePaths.databaseFileName);
        }
        final mediaDir = Directory(mediaDirPath);
        if (mediaDir.existsSync()) {
          for (final entity in mediaDir.listSync(recursive: true)) {
            if (entity is File) {
              final rel = p
                  .relative(entity.path, from: mediaDirPath)
                  .replaceAll('\\', '/');
              encoder.addFileSync(
                entity,
                '${AppStoragePaths.mediaFolderName}/$rel',
              );
            }
          }
        }
      } finally {
        encoder.closeSync();
      }
    });

    return destinationZip;
  }

  Future<void> _copyToRelativePath(File sourceFile, String relPath) async {
    if (!await sourceFile.exists()) {
      throw FileSystemException(
          'Source media file does not exist.', sourceFile.path);
    }
    final destFile = _paths.resolveSafeMediaPath(relPath);
    await destFile.parent.create(recursive: true);
    await sourceFile.copy(destFile.path);
  }

  String _validatedExtension(
    String filePath, {
    required Set<String> allowed,
    required String mediaKind,
  }) {
    final rawExt = p.extension(filePath).toLowerCase().replaceFirst('.', '');
    if (!allowed.contains(rawExt)) {
      throw UnsupportedMediaFormatException(rawExt, mediaKind);
    }
    return rawExt;
  }

  String _sanitizeId(String raw) =>
      raw.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
}
