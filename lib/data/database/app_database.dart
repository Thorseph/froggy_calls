import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

import '../../core/storage/app_storage_paths.dart';
import 'tables.dart';

part 'app_database.g.dart';

/// Offline-first SQLite database for Froggy Calls (v1.0 schema).
///
/// Generated code (`app_database.g.dart`) is gitignored by policy. After
/// modifying tables or queries, run:
/// `dart run build_runner build --delete-conflicting-outputs`
@DriftDatabase(
  tables: [
    SpeciesProfiles,
    AudioRecordings,
    Detections,
    SpeciesPackImports,
    AppSettings,
    SpeciesAudioSamples,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  /// Opens (or creates) the production SQLite file at
  /// `%LOCALAPPDATA%\FroggyCalls\froggy_calls.sqlite` on a background isolate.
  factory AppDatabase.openLocal(AppStoragePaths storagePaths) {
    final File dbFile = storagePaths.databaseFile;
    return AppDatabase(NativeDatabase.createInBackground(dbFile));
  }

  /// Opens an in-memory or custom [QueryExecutor] database for unit tests.
  factory AppDatabase.forTesting(QueryExecutor executor) {
    return AppDatabase(executor);
  }

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
        },
        onUpgrade: (Migrator m, int from, int to) async {
          if (from < 2) {
            await m.createTable(speciesAudioSamples);
          }
        },
        beforeOpen: (OpeningDetails details) async {
          // Enforce foreign-key constraints (including `KeyAction.restrict`
          // for safe species retirement and `KeyAction.cascade` on recordings).
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );
}
