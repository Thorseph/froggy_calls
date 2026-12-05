import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../storage/app_storage_paths.dart';

enum LogLevel {
  debug('DEBUG'),
  info('INFO'),
  warning('WARN'),
  error('ERROR');

  const LogLevel(this.label);
  final String label;
}

/// Rotating plain-text logger writing diagnostics to
/// `%LOCALAPPDATA%\FroggyCalls\logs\froggy_calls.log` on Windows.
class AppLogger {
  AppLogger(
    this._paths, {
    this.maxFileSizeBytes = 2 * 1024 * 1024,
    this.maxRotatedFiles = 3,
  });

  static const String currentLogFileName = 'froggy_calls.log';

  final AppStoragePaths _paths;
  final int maxFileSizeBytes;
  final int maxRotatedFiles;

  Future<void> _writeChain = Future<void>.value();

  File get currentLogFile =>
      File(p.join(_paths.logsDir.path, currentLogFileName));

  void debug(String message, {String? scope}) =>
      _enqueue(LogLevel.debug, message, scope: scope);

  void info(String message, {String? scope}) =>
      _enqueue(LogLevel.info, message, scope: scope);

  void warning(String message, {String? scope}) =>
      _enqueue(LogLevel.warning, message, scope: scope);

  void error(
    String message, {
    String? scope,
    Object? error,
    StackTrace? stackTrace,
  }) {
    final buffer = StringBuffer(message);
    if (error != null) {
      buffer.write(' | error=$error');
    }
    if (stackTrace != null) {
      buffer.write('\n$stackTrace');
    }
    _enqueue(LogLevel.error, buffer.toString(), scope: scope);
  }

  /// Waits for all queued log entries to finish flushing to disk.
  Future<void> flush() => _writeChain;

  void _enqueue(LogLevel level, String message, {String? scope}) {
    final timestamp = DateTime.now().toUtc().toIso8601String();
    final scopeTag = (scope != null && scope.isNotEmpty) ? '[$scope] ' : '';
    final line = '[$timestamp] [${level.label}] $scopeTag$message\n';

    _writeChain = _writeChain.then((_) async {
      try {
        await _paths.logsDir.create(recursive: true);
        await _rotateIfNeeded();
        await currentLogFile.writeAsString(
          line,
          mode: FileMode.append,
          flush: true,
        );
      } catch (_) {
        // Diagnostics logging must never crash the main application workflow.
      }
    });
  }

  Future<void> _rotateIfNeeded() async {
    if (!await currentLogFile.exists()) return;
    final length = await currentLogFile.length();
    if (length < maxFileSizeBytes) return;

    for (var i = maxRotatedFiles; i >= 1; i--) {
      final target =
          File(p.join(_paths.logsDir.path, '$currentLogFileName.$i'));
      if (i == maxRotatedFiles) {
        if (await target.exists()) {
          await target.delete();
        }
      }
      final source = i == 1
          ? currentLogFile
          : File(p.join(_paths.logsDir.path, '$currentLogFileName.${i - 1}'));
      if (await source.exists()) {
        await source.rename(target.path);
      }
    }
  }
}
