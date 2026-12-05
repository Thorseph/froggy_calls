import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/audio_engine/analysis_orchestrator.dart';
import '../../data/audio_engine/analysis_port.dart';
import '../../data/audio_engine/audio_file_inspector.dart';
import '../../data/audio_engine/http_analysis_adapter.dart';
import '../../data/audio_engine/mock_analysis_adapter.dart';
import '../../data/audio_engine/spectrogram_engine.dart';
import '../../data/database/app_database.dart';
import '../../data/media_store/media_store.dart';
import '../../data/repositories/recording_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../data/repositories/species_repository.dart';
import '../../data/species_pack/species_pack_service.dart';
import '../logging/app_logger.dart';
import '../storage/app_storage_paths.dart';

/// Must be overridden at app startup in `main.dart` (or in tests) after
/// `await AppStoragePaths.initialize()`.
final appStoragePathsProvider = Provider<AppStoragePaths>((ref) {
  throw UnimplementedError(
    'appStoragePathsProvider must be overridden before running the app.',
  );
});

final appLoggerProvider = Provider<AppLogger>((ref) {
  return AppLogger(ref.watch(appStoragePathsProvider));
});

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase.openLocal(ref.watch(appStoragePathsProvider));
  ref.onDispose(db.close);
  return db;
});

final speciesRepositoryProvider = Provider<SpeciesRepository>((ref) {
  return SpeciesRepository(ref.watch(appDatabaseProvider));
});

final recordingRepositoryProvider = Provider<RecordingRepository>((ref) {
  return RecordingRepository(ref.watch(appDatabaseProvider));
});

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  return SettingsRepository(ref.watch(appDatabaseProvider));
});

final mediaStoreProvider = Provider<MediaStore>((ref) {
  return MediaStore(ref.watch(appStoragePathsProvider));
});

final audioFileInspectorProvider = Provider<AudioFileInspector>((ref) {
  return const AudioFileInspector();
});

final spectrogramEngineProvider = Provider<SpectrogramEngine>((ref) {
  return const SpectrogramEngine();
});

final speciesPackServiceProvider = Provider<SpeciesPackService>((ref) {
  return SpeciesPackService(
    speciesRepo: ref.watch(speciesRepositoryProvider),
    mediaStore: ref.watch(mediaStoreProvider),
  );
});

enum AnalysisEngineKind {
  mock('mock', 'Mock Frog Matcher (v0.1)'),
  localHttp('http', 'Local HTTP Adapter (v1.0)');

  const AnalysisEngineKind(this.wireValue, this.displayName);
  final String wireValue;
  final String displayName;
}

class EngineSettingsState {
  const EngineSettingsState({
    this.engineKind = AnalysisEngineKind.mock,
    this.httpEndpoint = SettingsRepository.defaultHttpEndpoint,
    this.minConfidence = SettingsRepository.defaultMinConfidence,
    this.onlineMode = false,
  });

  final AnalysisEngineKind engineKind;
  final String httpEndpoint;
  final double minConfidence;
  final bool onlineMode;

  EngineSettingsState copyWith({
    AnalysisEngineKind? engineKind,
    String? httpEndpoint,
    double? minConfidence,
    bool? onlineMode,
  }) {
    return EngineSettingsState(
      engineKind: engineKind ?? this.engineKind,
      httpEndpoint: httpEndpoint ?? this.httpEndpoint,
      minConfidence: minConfidence ?? this.minConfidence,
      onlineMode: onlineMode ?? this.onlineMode,
    );
  }
}

class EngineSettingsNotifier extends Notifier<EngineSettingsState> {
  @override
  EngineSettingsState build() {
    Future<void>.microtask(_loadFromDb);
    return const EngineSettingsState();
  }

  Future<void> _loadFromDb() async {
    final repo = ref.read(settingsRepositoryProvider);
    final engineWire = await repo.getString(
      SettingsRepository.keyActiveEngine,
      fallback: SettingsRepository.defaultEngine,
    );
    final endpoint = await repo.getString(
      SettingsRepository.keyHttpEndpoint,
      fallback: SettingsRepository.defaultHttpEndpoint,
    );
    final minConf = await repo.getDouble(
      SettingsRepository.keyMinConfidence,
      fallback: SettingsRepository.defaultMinConfidence,
    );
    final online = await repo.getBool(
      SettingsRepository.keyOnlineMode,
      fallback: false,
    );
    state = EngineSettingsState(
      engineKind: engineWire == AnalysisEngineKind.localHttp.wireValue
          ? AnalysisEngineKind.localHttp
          : AnalysisEngineKind.mock,
      httpEndpoint: endpoint,
      minConfidence: minConf,
      onlineMode: online,
    );
  }

  Future<void> setEngineKind(AnalysisEngineKind kind) async {
    state = state.copyWith(engineKind: kind);
    await ref
        .read(settingsRepositoryProvider)
        .setString(SettingsRepository.keyActiveEngine, kind.wireValue);
  }

  Future<void> setHttpEndpoint(String endpoint) async {
    final trimmed = endpoint.trim();
    state = state.copyWith(httpEndpoint: trimmed);
    await ref
        .read(settingsRepositoryProvider)
        .setString(SettingsRepository.keyHttpEndpoint, trimmed);
  }

  Future<void> setMinConfidence(double value) async {
    final clamped = value.clamp(0.0, 1.0);
    state = state.copyWith(minConfidence: clamped);
    await ref
        .read(settingsRepositoryProvider)
        .setDouble(SettingsRepository.keyMinConfidence, clamped);
  }

  Future<void> setOnlineMode(bool enabled) async {
    state = state.copyWith(onlineMode: enabled);
    await ref
        .read(settingsRepositoryProvider)
        .setBool(SettingsRepository.keyOnlineMode, enabled);
  }
}

final engineSettingsProvider =
    NotifierProvider<EngineSettingsNotifier, EngineSettingsState>(
  EngineSettingsNotifier.new,
);

final audioAnalysisPortProvider = Provider<AudioAnalysisPort>((ref) {
  final settings = ref.watch(engineSettingsProvider);
  if (settings.engineKind == AnalysisEngineKind.localHttp) {
    return HttpAudioAnalysisAdapter(baseUrl: settings.httpEndpoint);
  }
  return MockAudioAnalysisAdapter();
});

final analysisOrchestratorProvider = Provider<AnalysisOrchestrator>((ref) {
  return AnalysisOrchestrator(
    recordingRepo: ref.watch(recordingRepositoryProvider),
    speciesRepo: ref.watch(speciesRepositoryProvider),
    logger: ref.watch(appLoggerProvider),
  );
});
