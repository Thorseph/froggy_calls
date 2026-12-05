import 'package:drift/drift.dart';

import '../database/app_database.dart';

/// Persisted workspace preferences stored in SQLite `app_settings`.
class SettingsRepository {
  SettingsRepository(this._db);

  final AppDatabase _db;

  static const String keyActiveEngine = 'active_engine';
  static const String keyHttpEndpoint = 'http_endpoint';
  static const String keyOnlineMode = 'online_mode';
  static const String keyMinConfidence = 'min_confidence';

  static const String defaultEngine = 'mock';
  static const String defaultHttpEndpoint = 'http://127.0.0.1:8765';
  static const double defaultMinConfidence = 0.50;

  Future<String> getString(String key, {required String fallback}) async {
    final row = await (_db.select(_db.appSettings)
          ..where((t) => t.key.equals(key)))
        .getSingleOrNull();
    return row?.value ?? fallback;
  }

  Future<void> setString(String key, String value) async {
    await _db.into(_db.appSettings).insertOnConflictUpdate(
          AppSettingsCompanion.insert(
            key: key,
            value: value,
            updatedAt: Value(DateTime.now().toUtc()),
          ),
        );
  }

  Future<bool> getBool(String key, {required bool fallback}) async {
    final raw = await getString(key, fallback: fallback.toString());
    return raw.toLowerCase() == 'true';
  }

  Future<void> setBool(String key, bool value) =>
      setString(key, value.toString());

  Future<double> getDouble(String key, {required double fallback}) async {
    final raw = await getString(key, fallback: fallback.toString());
    return double.tryParse(raw) ?? fallback;
  }

  Future<void> setDouble(String key, double value) =>
      setString(key, value.toStringAsFixed(2));
}
