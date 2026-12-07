import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:froggy_calls/data/audio_engine/audio_file_inspector.dart';
import 'package:froggy_calls/data/audio_engine/spectrogram_engine.dart';
import 'package:froggy_calls/data/database/app_database.dart';
import 'package:froggy_calls/data/repositories/recording_repository.dart';

/// On-demand 512 MB (~96-minute mono WAV) SLA benchmark (`06_qa_and_testing.md`
/// §6.6). Run with:
///   dart run tool/generate_stress_wav.dart 512 build/stress_512mb.wav
///   flutter test tool/stress_512mb_benchmark.dart
void main() {
  test('512 MB WAV ingestion and spectrogram window SLAs', () async {
    final wavPath =
        Platform.environment['FROGGY_STRESS_WAV'] ?? 'build/stress_512mb.wav';
    final wavFile = File(wavPath);
    expect(await wavFile.exists(), isTrue, reason: 'Stress WAV missing');

    const inspector = AudioFileInspector();
    const engine = SpectrogramEngine();
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = RecordingRepository(db);

    final swIngest = Stopwatch()..start();
    final meta = await inspector.inspect(wavFile);
    await repo.addRecording(
      title: '512 MB Stress Test',
      sourceFilePath: meta.filePath,
      fileName: meta.fileName,
      fileFormat: meta.fileFormat,
      fileSizeBytes: meta.fileSizeBytes,
      sampleRateHz: meta.sampleRateHz,
      channels: meta.channels,
      durationMs: meta.durationMs,
    );
    swIngest.stop();

    final swFullZoom = Stopwatch()..start();
    final fullSpec = await engine.computeForFileWindow(
      metadata: meta,
      windowStartSec: 0,
    );
    swFullZoom.stop();

    final swPanZoom = Stopwatch()..start();
    final zoomSpec = await engine.computeForFileWindow(
      metadata: meta,
      windowStartSec: 1800.0,
      windowEndSec: 1810.0,
    );
    swPanZoom.stop();

    final rssMb = ProcessInfo.currentRss / (1024 * 1024);

    // ignore: avoid_print
    print(
      '512MB_BENCHMARK: size=${(meta.fileSizeBytes / (1024 * 1024)).toStringAsFixed(2)}MB '
      'duration=${((meta.durationMs ?? 0) / 60000.0).toStringAsFixed(1)}min '
      'ingestMs=${swIngest.elapsedMilliseconds} '
      'fullSpecMs=${swFullZoom.elapsedMilliseconds} (${fullSpec.columns.length} cols) '
      'zoom10sMs=${swPanZoom.elapsedMilliseconds} (${zoomSpec.columns.length} cols) '
      'rssMB=${rssMb.toStringAsFixed(1)}',
    );

    expect(swIngest.elapsedMilliseconds, lessThan(2000));
    expect(rssMb, lessThan(600.0));
    expect(fullSpec.columns, isNotEmpty);
    expect(zoomSpec.columns, isNotEmpty);
  });
}
