import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Thrown when a relative media path attempts to escape the managed `media/`
/// directory (for example, via `..` segments or an absolute path in an
/// untrusted `.frogpack.zip` archive).
class UnsafeMediaPathException implements Exception {
  const UnsafeMediaPathException(this.rawPath, this.reason);

  final String rawPath;
  final String reason;

  @override
  String toString() => 'UnsafeMediaPathException("$rawPath"): $reason';
}

/// Canonical local storage layout for Froggy Calls.
///
/// On Windows (v1.0 primary target), resolves to:
/// `%LOCALAPPDATA%\FroggyCalls\`
/// ├── `froggy_calls.sqlite`
/// ├── `media\`
/// └── `logs\`
class AppStoragePaths {
  const AppStoragePaths({required this.rootDir});

  static const String appFolderName = 'FroggyCalls';
  static const String databaseFileName = 'froggy_calls.sqlite';
  static const String mediaFolderName = 'media';
  static const String logsFolderName = 'logs';

  final Directory rootDir;

  File get databaseFile => File(p.join(rootDir.path, databaseFileName));
  Directory get mediaDir => Directory(p.join(rootDir.path, mediaFolderName));
  Directory get logsDir => Directory(p.join(rootDir.path, logsFolderName));

  /// Resolves the platform-appropriate storage root and ensures `rootDir`,
  /// `media/`, and `logs/` exist on disk.
  static Future<AppStoragePaths> initialize({
    Directory? overrideRootDir,
  }) async {
    final Directory resolvedRoot =
        overrideRootDir ?? await _resolveDefaultRootDir();
    final paths = AppStoragePaths(rootDir: resolvedRoot);
    await paths.ensureDirectoriesExist();
    return paths;
  }

  static Future<Directory> _resolveDefaultRootDir() async {
    if (Platform.isWindows) {
      final localAppData = Platform.environment['LOCALAPPDATA'];
      if (localAppData != null && localAppData.trim().isNotEmpty) {
        return Directory(p.join(localAppData, appFolderName));
      }
    }
    final supportDir = await getApplicationSupportDirectory();
    return Directory(p.join(supportDir.path, appFolderName));
  }

  Future<void> ensureDirectoriesExist() async {
    await rootDir.create(recursive: true);
    await mediaDir.create(recursive: true);
    await logsDir.create(recursive: true);
  }

  /// Safely resolves a relative path stored in SQLite (e.g.
  /// `photos/dryophytes_versicolor.jpg`) into the managed `media/` directory.
  ///
  /// Throws [UnsafeMediaPathException] if the path is empty, absolute, or
  /// attempts directory traversal outside [mediaDir].
  File resolveSafeMediaPath(String relativePath) {
    final trimmed = relativePath.trim();
    if (trimmed.isEmpty) {
      throw UnsafeMediaPathException(relativePath, 'Path must not be empty.');
    }

    // Normalize both POSIX and Windows separators before inspecting segments.
    final normalizedPosix = trimmed.replaceAll('\\', '/');
    if (p.isAbsolute(trimmed) ||
        normalizedPosix.startsWith('/') ||
        RegExp(r'^[a-zA-Z]:').hasMatch(normalizedPosix)) {
      throw UnsafeMediaPathException(
        relativePath,
        'Media paths stored in SQLite must be relative.',
      );
    }

    final segments = normalizedPosix.split('/');
    if (segments.any((segment) => segment == '..')) {
      throw UnsafeMediaPathException(
        relativePath,
        'Directory traversal ("..") is not permitted.',
      );
    }

    final basePath = p.normalize(mediaDir.absolute.path);
    final candidatePath = p.normalize(p.joinAll([basePath, ...segments]));

    if (!p.isWithin(basePath, candidatePath)) {
      throw UnsafeMediaPathException(
        relativePath,
        'Resolved path escapes the managed media directory.',
      );
    }

    return File(candidatePath);
  }
}
