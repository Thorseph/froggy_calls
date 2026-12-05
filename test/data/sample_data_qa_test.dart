import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:froggy_calls/core/storage/app_storage_paths.dart';
import 'package:froggy_calls/data/audio_engine/analysis_port.dart';
import 'package:froggy_calls/data/audio_engine/audio_file_inspector.dart';
import 'package:froggy_calls/data/audio_engine/mock_analysis_adapter.dart';
import 'package:froggy_calls/data/database/app_database.dart';
import 'package:froggy_calls/data/media_store/media_store.dart';
import 'package:froggy_calls/data/repositories/recording_repository.dart';
import 'package:froggy_calls/data/repositories/species_repository.dart';
import 'package:froggy_calls/data/species_pack/species_pack_service.dart';

void main() {
  test('sample_data/ fixtures pass inspector, mock sidecar, and pack preview',
      () async {
    const inspector = AudioFileInspector();
    final mock = MockAudioAnalysisAdapter(simulatedDelay: Duration.zero);

    // 1. Chorus WAV + sidecar .mock.json
    final chorus = File('sample_data/sample_frog_chorus.wav');
    final chorusMeta = await inspector.inspect(chorus);
    expect(chorusMeta.sampleRateHz, 16000);
    expect(chorusMeta.durationMs, inInclusiveRange(5950, 6050));

    final chorusRes = await mock.analyzeAudio(
      AnalysisRequest(audioFileId: 'sample-01', audioPath: chorus.path),
    );
    expect(chorusRes.detections.length, 2);
    expect(
      chorusRes.detections.first.scientificName,
      'Dryophytes versicolor',
    );
    expect(
      chorusRes.detections.last.classificationType,
      DetectionClassification.unknownFrog,
    );

    // 2. Silence WAV -> 0 detections
    final silence = File('sample_data/silence_test_5s.wav');
    final silenceRes = await mock.analyzeAudio(
      AnalysisRequest(audioFileId: 'silence-01', audioPath: silence.path),
    );
    expect(silenceRes.detections, isEmpty);

    // 3. Malformed WAV -> UnsupportedAudioFormatException
    await expectLater(
      () => inspector.inspect(File('sample_data/malformed_header.wav')),
      throwsA(isA<UnsupportedAudioFormatException>()),
    );

    // 4. Sample .frogpack.zip -> valid 2 species preview & commit
    final tempDir = await Directory.systemTemp.createTemp('froggy_sample_qa_');
    addTearDown(() => tempDir.delete(recursive: true));
    final storage = await AppStoragePaths.initialize(overrideRootDir: tempDir);
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    final speciesRepo = SpeciesRepository(db);
    final packService = SpeciesPackService(
      speciesRepo: speciesRepo,
      mediaStore: MediaStore(storage),
    );
    final preview = await packService.previewFile(
      File('sample_data/sample_species_pack.frogpack.zip'),
    );
    expect(preview.newCount, 2);
    expect(preview.warnings, isEmpty);

    final result = await packService.commitImport(
      preview: preview,
      strategy: SpeciesMergeStrategy.skipExisting,
    );
    expect(result.insertedCount, 2);
  });
}
