import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:froggy_calls/core/logging/app_logger.dart';
import 'package:froggy_calls/core/storage/app_storage_paths.dart';
import 'package:froggy_calls/data/audio_engine/analysis_orchestrator.dart';
import 'package:froggy_calls/data/audio_engine/analysis_port.dart';
import 'package:froggy_calls/data/audio_engine/http_analysis_adapter.dart';
import 'package:froggy_calls/data/audio_engine/mock_analysis_adapter.dart';
import 'package:froggy_calls/data/database/app_database.dart';
import 'package:froggy_calls/data/repositories/recording_repository.dart';
import 'package:froggy_calls/data/repositories/species_repository.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as p;

class MockDio extends Mock implements Dio {}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('froggy_port_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('MockAudioAnalysisAdapter', () {
    test('returns deterministic KNOWN + UNKNOWN_FROG detections for valid WAV',
        () async {
      final wav = File(p.join(tempDir.path, 'wetland_evening.wav'));
      await wav.writeAsBytes(List<int>.filled(64, 0));

      final adapter = MockAudioAnalysisAdapter(simulatedDelay: Duration.zero);
      final health = await adapter.checkHealth();
      expect(health.isHealthy, isTrue);
      expect(health.contractVersion, '1.0');

      final res = await adapter.analyzeAudio(
        AnalysisRequest(
          audioFileId: 'rec-001',
          audioPath: wav.path,
          metadata: const {'duration_sec': 40.0},
        ),
      );
      expect(res.detections.length, 4);
      expect(
        res.detections
            .where((d) => d.classificationType == DetectionClassification.known)
            .length,
        3,
      );
      expect(
        res.detections
            .where(
              (d) =>
                  d.classificationType == DetectionClassification.unknownFrog,
            )
            .length,
        1,
      );
    });

    test('uses sidecar .mock.json when present and handles silence fixtures',
        () async {
      final chorus = File(p.join(tempDir.path, 'sample_frog_chorus.wav'));
      await chorus.writeAsBytes([1, 2, 3]);
      final sidecar = File('${chorus.path}.mock.json');
      await sidecar.writeAsString(
        jsonEncode({
          'contract_version': '1.0',
          'engine_name': 'mock-sidecar',
          'engine_version': '1.0.0',
          'audio_file_id': 'rec-sidecar',
          'detections': [
            {
              'segment_id': 'seg-1',
              'start_sec': 2.0,
              'end_sec': 4.5,
              'classification_type': 'KNOWN',
              'scientific_name': 'Dryophytes versicolor',
              'gbif_taxon_key': '2427545',
              'confidence': 0.96,
              'low_freq_hz': 1800,
              'high_freq_hz': 2600,
            },
          ],
        }),
      );

      final adapter = MockAudioAnalysisAdapter(simulatedDelay: Duration.zero);
      final sidecarRes = await adapter.analyzeAudio(
        AnalysisRequest(audioFileId: 'rec-sidecar', audioPath: chorus.path),
      );
      expect(sidecarRes.engineName, 'mock-sidecar');
      expect(sidecarRes.detections.single.segmentId, 'seg-1');

      final silence = File(p.join(tempDir.path, 'edge_silence_10s.wav'));
      await silence.writeAsBytes([0, 0, 0]);
      final silenceRes = await adapter.analyzeAudio(
        AnalysisRequest(audioFileId: 'rec-silence', audioPath: silence.path),
      );
      expect(silenceRes.detections, isEmpty);
    });

    test('throws typed exceptions for missing or malformed files', () async {
      final adapter = MockAudioAnalysisAdapter(simulatedDelay: Duration.zero);
      await expectLater(
        () => adapter.analyzeAudio(
          AnalysisRequest(
            audioFileId: 'missing',
            audioPath: p.join(tempDir.path, 'missing.wav'),
          ),
        ),
        throwsA(
          isA<AnalysisPortException>().having(
            (e) => e.code,
            'code',
            AnalysisPortErrorCode.fileNotFound,
          ),
        ),
      );

      final malformed = File(p.join(tempDir.path, 'malformed_header.wav'));
      await malformed.writeAsBytes([1, 2]);
      await expectLater(
        () => adapter.analyzeAudio(
          AnalysisRequest(audioFileId: 'bad', audioPath: malformed.path),
        ),
        throwsA(
          isA<AnalysisPortException>().having(
            (e) => e.code,
            'code',
            AnalysisPortErrorCode.unsupportedFormat,
          ),
        ),
      );
    });
  });

  group('HttpAudioAnalysisAdapter contract & error mapping', () {
    late MockDio mockDio;
    late HttpAudioAnalysisAdapter adapter;

    setUp(() {
      mockDio = MockDio();
      adapter = HttpAudioAnalysisAdapter(
        baseUrl: 'http://127.0.0.1:8765',
        dio: mockDio,
      );
    });

    test('parses valid /v1/health and /v1/analyze responses', () async {
      when(() => mockDio.get<dynamic>('http://127.0.0.1:8765/v1/health'))
          .thenAnswer(
        (_) async => Response<dynamic>(
          requestOptions: RequestOptions(path: '/v1/health'),
          statusCode: 200,
          data: {
            'status': 'ok',
            'contract_version': '1.0',
            'engine_name': 'amphibinet-local-cnn',
            'engine_version': '1.2.0',
            'supported_formats': ['wav', 'mp3', 'flac', 'ogg'],
            'max_file_size_mb': 512,
          },
        ),
      );

      final health = await adapter.checkHealth();
      expect(health.isHealthy, isTrue);
      expect(health.engineName, 'amphibinet-local-cnn');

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
          data: {
            'contract_version': '1.0',
            'engine_name': 'amphibinet-local-cnn',
            'engine_version': '1.2.0',
            'audio_file_id': 'rec-1',
            'detections': [
              {
                'segment_id': 'seg-1',
                'start_sec': 1.5,
                'end_sec': 3.0,
                'classification_type': 'KNOWN',
                'scientific_name': 'Dryophytes versicolor',
                'gbif_taxon_key': '2427545',
                'confidence': 0.91,
              },
            ],
          },
        ),
      );

      final res = await adapter.analyzeAudio(
        const AnalysisRequest(
          audioFileId: 'rec-1',
          audioPath: r'C:\Field\pond.wav',
        ),
      );
      expect(res.detections.length, 1);
      expect(res.detections.single.scientificName, 'Dryophytes versicolor');
    });

    test('maps HTTP 400/404/413/415/426/500/504 and Dio timeouts cleanly',
        () async {
      final statusExpectations = <int, AnalysisPortErrorCode>{
        400: AnalysisPortErrorCode.invalidRequest,
        404: AnalysisPortErrorCode.fileNotFound,
        413: AnalysisPortErrorCode.fileTooLarge,
        415: AnalysisPortErrorCode.unsupportedFormat,
        426: AnalysisPortErrorCode.contractVersionMismatch,
        500: AnalysisPortErrorCode.internalEngineError,
        504: AnalysisPortErrorCode.engineTimeout,
      };

      for (final entry in statusExpectations.entries) {
        when(
          () => mockDio.post<dynamic>(
            'http://127.0.0.1:8765/v1/analyze',
            data: any(named: 'data'),
            options: any(named: 'options'),
          ),
        ).thenAnswer(
          (_) async => Response<dynamic>(
            requestOptions: RequestOptions(path: '/v1/analyze'),
            statusCode: entry.key,
            data: {
              'contract_version': '1.0',
              'error': {
                'code': entry.value.wireCode,
                'message': 'Simulated ${entry.key}',
              },
            },
          ),
        );

        await expectLater(
          () => adapter.analyzeAudio(
            const AnalysisRequest(audioFileId: 'r', audioPath: 'a.wav'),
          ),
          throwsA(
            isA<AnalysisPortException>().having(
              (e) => e.code,
              'code',
              entry.value,
            ),
          ),
        );
      }

      when(
        () => mockDio.post<dynamic>(
          'http://127.0.0.1:8765/v1/analyze',
          data: any(named: 'data'),
          options: any(named: 'options'),
        ),
      ).thenThrow(
        DioException(
          requestOptions: RequestOptions(path: '/v1/analyze'),
          type: DioExceptionType.connectionError,
          message: 'Connection refused',
        ),
      );

      await expectLater(
        () => adapter.analyzeAudio(
          const AnalysisRequest(audioFileId: 'r', audioPath: 'a.wav'),
        ),
        throwsA(
          isA<AnalysisPortException>().having(
            (e) => e.code,
            'code',
            AnalysisPortErrorCode.engineUnreachable,
          ),
        ),
      );
    });
  });

  group('AnalysisOrchestrator', () {
    test('resolves KNOWN detections to local species and stores UNKNOWN_FROG',
        () async {
      final paths = await AppStoragePaths.initialize(overrideRootDir: tempDir);
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      final speciesRepo = SpeciesRepository(db);
      final recordingRepo = RecordingRepository(db);
      final logger = AppLogger(paths);

      final grayId = await speciesRepo.createSpecies(
        commonName: 'Gray Treefrog',
        scientificName: 'Dryophytes versicolor',
        gbifTaxonKey: 2427545,
      );

      final wav = File(p.join(tempDir.path, 'orch_test.wav'));
      await wav.writeAsBytes([1, 2, 3, 4]);

      final recId = await recordingRepo.addRecording(
        title: 'Orchestrator Pond',
        sourceFilePath: wav.path,
        fileName: 'orch_test.wav',
        fileFormat: 'wav',
        fileSizeBytes: 4,
        durationMs: 20000,
      );
      final rec = (await recordingRepo.getRecording(recId))!;

      final orchestrator = AnalysisOrchestrator(
        recordingRepo: recordingRepo,
        speciesRepo: speciesRepo,
        logger: logger,
      );

      final summary = await orchestrator.runAnalysis(
        recording: rec,
        port: MockAudioAnalysisAdapter(simulatedDelay: Duration.zero),
      );
      await logger.flush();

      expect(summary.totalDetections, 4);
      expect(summary.knownMatchedCount, 1);
      expect(summary.unknownCount, 1);
      expect(
        summary.uncatalogedKnownSpeciesNames,
        containsAll(['Lithobates catesbeianus', 'Pseudacris crucifer']),
      );

      final stored = await recordingRepo.getDetectionsForRecording(recId);
      expect(stored.length, 4);
      expect(stored.first.speciesUuid, grayId);
      expect(stored.first.labelStatus, 'suggested');
      expect(
        stored.where((d) => d.labelStatus == 'unknown_frog').single.speciesUuid,
        isNull,
      );
    });
  });
}
