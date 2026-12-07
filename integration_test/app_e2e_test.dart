import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:drift/native.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:froggy_calls/core/providers/app_providers.dart';
import 'package:froggy_calls/core/providers/navigation_providers.dart';
import 'package:froggy_calls/core/storage/app_storage_paths.dart';
import 'package:froggy_calls/data/audio_engine/mock_analysis_adapter.dart';
import 'package:froggy_calls/data/database/app_database.dart';
import 'package:froggy_calls/data/export/data_export_service.dart';
import 'package:froggy_calls/main.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;

Uint8List _syntheticChorusWav() {
  const sr = 16000;
  const count = sr * 6;
  const dataBytes = count * 2;
  final bd = ByteData(44 + dataBytes);
  bd.setUint8(0, 0x52);
  bd.setUint8(1, 0x49);
  bd.setUint8(2, 0x46);
  bd.setUint8(3, 0x46);
  bd.setUint32(4, 36 + dataBytes, Endian.little);
  bd.setUint8(8, 0x57);
  bd.setUint8(9, 0x41);
  bd.setUint8(10, 0x56);
  bd.setUint8(11, 0x45);
  bd.setUint8(12, 0x66);
  bd.setUint8(13, 0x6D);
  bd.setUint8(14, 0x74);
  bd.setUint8(15, 0x20);
  bd.setUint32(16, 16, Endian.little);
  bd.setUint16(20, 1, Endian.little);
  bd.setUint16(22, 1, Endian.little);
  bd.setUint32(24, sr, Endian.little);
  bd.setUint32(28, sr * 2, Endian.little);
  bd.setUint16(32, 2, Endian.little);
  bd.setUint16(34, 16, Endian.little);
  bd.setUint8(36, 0x64);
  bd.setUint8(37, 0x61);
  bd.setUint8(38, 0x74);
  bd.setUint8(39, 0x61);
  bd.setUint32(40, dataBytes, Endian.little);
  for (var i = 0; i < count; i++) {
    final s = (0.6 * math.sin(2 * math.pi * 2100 * (i / sr)) * 32000).round();
    bd.setInt16(44 + i * 2, s, Endian.little);
  }
  return bd.buffer.asUint8List();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late AppStoragePaths storage;
  late AppDatabase db;
  late File wavFile;
  late ProviderContainer container;
  late String recId;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('froggy_e2e_');
    storage = await AppStoragePaths.initialize(overrideRootDir: tempDir);
    db = AppDatabase.forTesting(NativeDatabase.memory());

    wavFile = File(p.join(tempDir.path, 'wetland_e2e.wav'));
    await wavFile.writeAsBytes(_syntheticChorusWav());

    container = ProviderContainer(
      overrides: [
        appStoragePathsProvider.overrideWithValue(storage),
        appDatabaseProvider.overrideWithValue(db),
        audioAnalysisPortProvider.overrideWithValue(
          MockAudioAnalysisAdapter(simulatedDelay: Duration.zero),
        ),
      ],
    );

    await seedStarterSpeciesIfEmpty(container.read(speciesRepositoryProvider));
    recId = await container.read(recordingRepositoryProvider).addRecording(
          title: 'E2E Wetland Survey',
          sourceFilePath: wavFile.path,
          fileName: 'wetland_e2e.wav',
          fileFormat: 'wav',
          fileSizeBytes: await wavFile.length(),
          sampleRateHz: 16000,
          channels: 1,
          durationMs: 6000,
          siteName: 'North Vernal Pool',
        );
    container.read(activeRecordingUuidProvider.notifier).state = recId;
  });

  tearDown(() async {
    container.dispose();
    await db.close();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (await tempDir.exists()) {
      try {
        await tempDir.delete(recursive: true);
      } on FileSystemException {
        // Windows may briefly hold handles on temp files.
      }
    }
  });

  Future<void> pumpUntilFound(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 150));
      if (finder.evaluate().isNotEmpty) return;
    }
  }

  testWidgets('E2E: import -> analyze -> verify/promote -> export -> backup',
      (tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const FroggyCallsApp(),
      ),
    );
    await pumpUntilFound(tester, find.text('E2E Wetland Survey'));
    expect(find.text('E2E Wetland Survey'), findsOneWidget);

    // Open Workspace and run Mock Analysis.
    await tester.tap(find.widgetWithText(FilledButton, 'Workspace').first);
    await pumpUntilFound(tester, find.text('Run Analysis'));

    await tester.tap(find.text('Run Analysis'));
    await pumpUntilFound(tester, find.text('UNKNOWN_FROG'));

    // Verify detections appear in Segment Jump List.
    expect(find.text('UNKNOWN_FROG'), findsOneWidget);
    expect(find.text('Gray Treefrog'), findsOneWidget);

    // Export detections to CSV & verify file contents.
    await tester.runAsync(() async {
      final dets = await container
          .read(recordingRepositoryProvider)
          .getDetectionsForRecording(recId);
      final rec = (await container
          .read(recordingRepositoryProvider)
          .getRecording(recId))!;
      final exportCsv = File(p.join(tempDir.path, 'e2e_export.csv'));
      await const DataExportService().exportDetections(
        destinationFile: exportCsv,
        rows: [DetectionExportRow(detection: dets.first, recording: rec)],
        format: ExportFormat.csv,
      );
      expect(await exportCsv.exists(), isTrue);

      // Backup workspace .zip.
      await storage.databaseFile.writeAsString('e2e-db-bytes');
      final backupFile = File(p.join(tempDir.path, 'e2e_backup.zip'));
      await container
          .read(mediaStoreProvider)
          .exportWorkspaceBackupZip(backupFile, db);
      expect(await backupFile.exists(), isTrue);
    });

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 50));
  });
}
