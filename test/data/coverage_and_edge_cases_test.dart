import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:froggy_calls/core/providers/app_providers.dart';
import 'package:froggy_calls/core/storage/app_storage_paths.dart';
import 'package:froggy_calls/data/audio_engine/analysis_port.dart';
import 'package:froggy_calls/data/audio_engine/audio_file_inspector.dart';
import 'package:froggy_calls/data/audio_engine/audio_playback_controller.dart';
import 'package:froggy_calls/data/audio_engine/http_analysis_adapter.dart';
import 'package:froggy_calls/data/database/app_database.dart';
import 'package:froggy_calls/data/media_store/media_store.dart';
import 'package:froggy_calls/data/repositories/recording_repository.dart';
import 'package:froggy_calls/data/repositories/settings_repository.dart';
import 'package:froggy_calls/data/repositories/species_repository.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as p;

class _MockDio extends Mock implements Dio {}

Uint8List _minimalFlacBytes() {
  final b = Uint8List(42);
  // 'fLaC'
  b[0] = 0x66;
  b[1] = 0x4C;
  b[2] = 0x61;
  b[3] = 0x43;
  // 44100 Hz (0xAC44) -> 20 bits: b[18]=0x0A, b[19]=0xC4, b[20]=0x40..
  b[18] = 0x0A;
  b[19] = 0xC4;
  b[20] = 0x40; // 1 channel (0 << 1), bps-1 upper nibble 0
  b[21] = 0xF0; // bps-1 = 15 (16-bit), totalSamples high nibble = 0
  b[24] = 0xAC;
  b[25] = 0x44; // 44100 samples = 1.0s
  return b;
}

Uint8List _minimalOggVorbisBytes() {
  final b = Uint8List(64);
  b[0] = 0x4F;
  b[1] = 0x67;
  b[2] = 0x67;
  b[3] = 0x53; // 'OggS'
  // 0x01 + 'vorbis' at offset 28
  b[28] = 0x01;
  b[29] = 0x76;
  b[30] = 0x6F;
  b[31] = 0x72;
  b[32] = 0x62;
  b[33] = 0x69;
  b[34] = 0x73;
  b[39] = 1; // channels
  ByteData.sublistView(b, 40, 44).setUint32(0, 48000, Endian.little);
  return b;
}

Uint8List _minimalMp3Bytes() {
  final b = Uint8List(32);
  b[0] = 0x49;
  b[1] = 0x44;
  b[2] = 0x33; // 'ID3'
  return b;
}

void main() {
  late Directory tempDir;
  late AppStoragePaths storage;
  late AppDatabase db;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('froggy_cov_');
    storage = await AppStoragePaths.initialize(overrideRootDir: tempDir);
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('AudioFileInspector FLAC/OGG/MP3 headers', () {
    const inspector = AudioFileInspector();

    test('parses valid FLAC, OGG Vorbis, and MP3 headers', () async {
      final flac = File(p.join(tempDir.path, 'clip.flac'));
      await flac.writeAsBytes(_minimalFlacBytes());
      final flacMeta = await inspector.inspect(flac);
      expect(flacMeta.fileFormat, 'flac');
      expect(flacMeta.sampleRateHz, 44100);
      expect(flacMeta.durationMs, inInclusiveRange(980, 1020));

      final ogg = File(p.join(tempDir.path, 'clip.ogg'));
      await ogg.writeAsBytes(_minimalOggVorbisBytes());
      final oggMeta = await inspector.inspect(ogg);
      expect(oggMeta.fileFormat, 'ogg');
      expect(oggMeta.sampleRateHz, 48000);

      final mp3 = File(p.join(tempDir.path, 'clip.mp3'));
      await mp3.writeAsBytes(_minimalMp3Bytes());
      final mp3Meta = await inspector.inspect(mp3);
      expect(mp3Meta.fileFormat, 'mp3');
    });

    test('rejects corrupted FLAC, OGG, and MP3 files', () async {
      for (final name in ['bad.flac', 'bad.ogg', 'bad.mp3']) {
        final f = File(p.join(tempDir.path, name));
        await f.writeAsBytes(List<int>.filled(64, 0));
        await expectLater(
          () => inspector.inspect(f),
          throwsA(isA<UnsupportedAudioFormatException>()),
        );
      }
    });
  });

  group('Repositories, MediaStore & SettingsNotifier', () {
    test(
        'updates recording metadata, detection labels, species, and audio media',
        () async {
      final speciesRepo = SpeciesRepository(db);
      final recRepo = RecordingRepository(db);
      final mediaStore = MediaStore(storage);

      final spId = await speciesRepo.createSpecies(
        commonName: 'Cricket Frog',
        scientificName: 'Acris crepitans',
      );
      final refAudio = File(p.join(tempDir.path, 'cricket.wav'));
      await refAudio.writeAsBytes(List<int>.filled(64, 1));
      final relAudio = await mediaStore.importReferenceAudioFile(
        refAudio,
        speciesUuid: spId,
      );
      expect(relAudio, 'reference_audio/${spId}_call.wav');

      await speciesRepo.updateSpecies(
        speciesUuid: spId,
        commonName: 'Northern Cricket Frog',
        scientificName: 'Acris crepitans',
        taxonomicFamily: 'Hylidae',
        minFreqHz: 2500,
        maxFreqHz: 4000,
        referenceAudioRelPath: relAudio,
      );
      await speciesRepo.archiveSpecies(spId);
      await speciesRepo.restoreSpecies(spId);
      final restored = await speciesRepo.getByUuid(spId);
      expect(restored?.commonName, 'Northern Cricket Frog');
      expect(restored?.isArchived, isFalse);

      final recId = await recRepo.addRecording(
        title: 'Creek 01',
        sourceFilePath: refAudio.path,
        fileName: 'cricket.wav',
        fileFormat: 'wav',
        fileSizeBytes: 64,
      );
      await recRepo.updateRecordingMetadata(
        recordingUuid: recId,
        title: 'Creek 01 Updated',
        siteName: 'Bull Creek',
        latitude: 30.3,
        longitude: -97.8,
        isLocationSensitive: false,
        notes: 'Clear night',
      );
      await recRepo.updateAnalysisStatus(recId, 'reviewed');
      final updatedRec = await recRepo.getRecording(recId);
      expect(updatedRec?.title, 'Creek 01 Updated');
      expect(updatedRec?.analysisStatus, 'reviewed');

      final detId = await recRepo.addDetection(
        recordingUuid: recId,
        startMs: 100,
        endMs: 500,
        sourceEngine: 'mock',
      );
      await recRepo.updateDetectionLabel(
        detectionUuid: detId,
        labelStatus: 'confirmed',
        speciesUuid: spId,
        reviewerNotes: 'Verified call',
      );
      final dets = await recRepo.getDetectionsForRecording(recId);
      expect(dets.single.labelStatus, 'confirmed');

      await recRepo.clearAutoDetectionsForRecording(recId);
      expect(await recRepo.getDetectionsForRecording(recId), isEmpty);
    });

    test(
        'EngineSettingsNotifier and AudioPlaybackNotifier update state cleanly',
        () async {
      final container = ProviderContainer(
        overrides: [
          appStoragePathsProvider.overrideWithValue(storage),
          appDatabaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(engineSettingsProvider.notifier);
      await notifier.setEngineKind(AnalysisEngineKind.localHttp);
      await notifier.setHttpEndpoint('http://127.0.0.1:9000');
      await notifier.setMinConfidence(0.75);
      await notifier.setOnlineMode(true);

      final state = container.read(engineSettingsProvider);
      expect(state.engineKind, AnalysisEngineKind.localHttp);
      expect(state.httpEndpoint, 'http://127.0.0.1:9000');
      expect(state.minConfidence, 0.75);
      expect(state.onlineMode, isTrue);

      final settingsRepo = container.read(settingsRepositoryProvider);
      expect(
        await settingsRepo.getString(
          SettingsRepository.keyActiveEngine,
          fallback: 'mock',
        ),
        'http',
      );

      final playback = container.read(audioPlaybackProvider.notifier);
      final wav = File(p.join(tempDir.path, 'pb.wav'));
      await wav.writeAsBytes([1, 2, 3, 4]);
      await playback.openFile(wav.path,
          knownDuration: const Duration(seconds: 5));
      await playback.play();
      await playback.togglePlayPause();
      await playback.seek(const Duration(seconds: 2));
      await playback.playSegment(
        const Duration(seconds: 1),
        const Duration(seconds: 2),
      );
      await playback.setSpeed(1.5);
      await playback.pause();

      final pbState = container.read(audioPlaybackProvider);
      expect(pbState.speed, 1.5);
      expect(pbState.isPlaying, isFalse);

      await playback.openFile(p.join(tempDir.path, 'missing.wav'));
      expect(container.read(audioPlaybackProvider).errorMessage, isNotNull);
    });
  });

  group('HttpAudioAnalysisAdapter edge cases', () {
    test('handles contract version mismatch, malformed JSON, and timeouts',
        () async {
      final mockDio = _MockDio();
      final adapter = HttpAudioAnalysisAdapter(dio: mockDio);

      when(() => mockDio.get<dynamic>('http://127.0.0.1:8765/v1/health'))
          .thenAnswer(
        (_) async => Response<dynamic>(
          requestOptions: RequestOptions(path: '/v1/health'),
          statusCode: 200,
          data: {
            'status': 'ok',
            'contract_version': '2.0',
            'engine_name': 'future-engine',
            'engine_version': '2.0.0',
          },
        ),
      );

      await expectLater(
        () => adapter.checkHealth(),
        throwsA(
          isA<AnalysisPortException>().having(
            (e) => e.code,
            'code',
            AnalysisPortErrorCode.contractVersionMismatch,
          ),
        ),
      );

      when(
        () => mockDio.post<dynamic>(
          'http://127.0.0.1:8765/v1/analyze',
          data: any(named: 'data'),
          options: any(named: 'options'),
        ),
      ).thenThrow(
        DioException(
          requestOptions: RequestOptions(path: '/v1/analyze'),
          type: DioExceptionType.receiveTimeout,
        ),
      );

      await expectLater(
        () => adapter.analyzeAudio(
          const AnalysisRequest(audioFileId: 'r1', audioPath: 'a.wav'),
        ),
        throwsA(
          isA<AnalysisPortException>().having(
            (e) => e.code,
            'code',
            AnalysisPortErrorCode.engineTimeout,
          ),
        ),
      );

      when(
        () => mockDio.post<dynamic>(
          'http://127.0.0.1:8765/v1/analyze',
          data: any(named: 'data'),
          options: any(named: 'options'),
        ),
      ).thenAnswer(
        (_) async => Response<dynamic>(
          requestOptions: RequestOptions(path: '/v1/analyze'),
          statusCode: 200,
          data: 'not-a-json-map',
        ),
      );

      await expectLater(
        () => adapter.analyzeAudio(
          const AnalysisRequest(audioFileId: 'r1', audioPath: 'a.wav'),
        ),
        throwsA(
          isA<AnalysisPortException>().having(
            (e) => e.code,
            'code',
            AnalysisPortErrorCode.malformedResponse,
          ),
        ),
      );
    });
  });
}
