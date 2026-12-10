import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:drift/native.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:froggy_calls/core/providers/app_providers.dart';
import 'package:froggy_calls/core/storage/app_storage_paths.dart';
import 'package:froggy_calls/core/theme/detection_status_style.dart';
import 'package:froggy_calls/data/audio_engine/mock_analysis_adapter.dart';
import 'package:froggy_calls/data/database/app_database.dart';
import 'package:froggy_calls/data/export/data_export_service.dart';
import 'package:froggy_calls/data/repositories/recording_repository.dart';
import 'package:froggy_calls/data/repositories/species_repository.dart';
import 'package:froggy_calls/features/modals/import_metadata_dialog.dart';
import 'package:froggy_calls/features/modals/species_editor_dialog.dart';
import 'package:froggy_calls/main.dart';
import 'package:path/path.dart' as p;

Uint8List _e2eWavBytes() {
  const sr = 16000;
  const count = sr * 4;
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
    final s = (0.5 * math.sin(2 * math.pi * 2100 * (i / sr)) * 32000).round();
    bd.setInt16(44 + i * 2, s, Endian.little);
  }
  return bd.buffer.asUint8List();
}

void main() {
  late Directory tempDir;
  late AppStoragePaths storage;
  late AppDatabase db;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('froggy_v1_wf_');
    storage = await AppStoragePaths.initialize(overrideRootDir: tempDir);
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (await tempDir.exists()) {
      try {
        await tempDir.delete(recursive: true);
      } on FileSystemException {
        // Windows may briefly hold a handle on newly closed temp log files.
      }
    }
  });

  group('DataExportService (CSV & JSON + Ecological GPS Privacy)', () {
    test(
        'redacts coordinates when isLocationSensitive is true and exports CSV/JSON',
        () async {
      final speciesRepo = SpeciesRepository(db);
      final spId = await speciesRepo.createSpecies(
        commonName: 'Gray Treefrog',
        scientificName: 'Dryophytes versicolor',
        gbifTaxonKey: 2427545,
      );
      final sp = (await speciesRepo.getByUuid(spId))!;
      final now = DateTime.now().toUtc();

      final sensitiveRec = AudioRecording(
        recordingUuid: 'rec-sens',
        title: 'Protected Bog',
        sourceFilePath: 'bog.wav',
        fileName: 'bog.wav',
        fileFormat: 'wav',
        fileSizeBytes: 1000,
        sampleRateHz: 44100,
        channels: 1,
        durationMs: 15000,
        recordedAt: now,
        siteName: 'Bog Alpha',
        latitude: 33.9137,
        longitude: -98.4934,
        isLocationSensitive: true,
        notes: 'Threatened chorus',
        analysisStatus: 'reviewed',
        syncStatus: 'local_only',
        createdAt: now,
        updatedAt: now,
      );
      final det = Detection(
        detectionUuid: 'det-1',
        recordingUuid: 'rec-sens',
        speciesUuid: spId,
        labelStatus: 'confirmed',
        startMs: 1200,
        endMs: 3400,
        minFreqHz: 1800,
        maxFreqHz: 2600,
        confidence: 0.92,
        sourceEngine: 'mock',
        reviewerNotes: 'Clean "trill", verified',
        syncStatus: 'local_only',
        createdAt: now,
        updatedAt: now,
      );

      const exporter = DataExportService();
      final csvFile = File(p.join(tempDir.path, 'detections.csv'));
      await exporter.exportDetections(
        destinationFile: csvFile,
        rows: [
          DetectionExportRow(
              detection: det, recording: sensitiveRec, species: sp)
        ],
        format: ExportFormat.csv,
        redactSensitiveCoordinates: true,
      );
      final csvText = await csvFile.readAsString();
      expect(csvText, contains('Dryophytes versicolor'));
      expect(csvText, contains('true'));
      expect(csvText, isNot(contains('33.913700')));

      final jsonFile = File(p.join(tempDir.path, 'detections.json'));
      await exporter.exportDetections(
        destinationFile: jsonFile,
        rows: [
          DetectionExportRow(
              detection: det, recording: sensitiveRec, species: sp)
        ],
        format: ExportFormat.json,
        redactSensitiveCoordinates: false,
      );
      final jsonMap =
          jsonDecode(await jsonFile.readAsString()) as Map<String, dynamic>;
      final firstDet =
          (jsonMap['detections'] as List).first as Map<String, dynamic>;
      expect(firstDet['latitude'], 33.9137);
      expect(firstDet['location_redacted'], isFalse);
    });
  });

  group('Starter catalog & Desktop Modals', () {
    test('seedStarterSpeciesIfEmpty populates 3 frogs once', () async {
      final speciesRepo = SpeciesRepository(db);
      await seedStarterSpeciesIfEmpty(speciesRepo);
      await seedStarterSpeciesIfEmpty(speciesRepo);
      final list = await speciesRepo.getSpeciesList();
      expect(list.length, 3);
      expect(
        list.map((e) => e.scientificName),
        containsAll([
          'Dryophytes versicolor',
          'Lithobates catesbeianus',
          'Pseudacris crucifer',
        ]),
      );
    });

    testWidgets('Modal A displays friendly error for unsupported file',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final badFile = File(p.join(tempDir.path, 'not_audio.txt'));
      await tester.runAsync(() => badFile.writeAsString('plain text'));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appStoragePathsProvider.overrideWithValue(storage),
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: ImportMetadataDialog(sourceFile: badFile),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 120)),
      );
      await tester.pump();
      expect(find.text('Could Not Import Audio File'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('Modal D validates required fields and saves new species',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      String? createdUuid;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appStoragePathsProvider.overrideWithValue(storage),
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: FilledButton(
                    onPressed: () async {
                      createdUuid = await showDialog<String>(
                        context: context,
                        builder: (_) => const SpeciesEditorDialog(),
                      );
                    },
                    child: const Text('Open Editor'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Editor'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Common Name *'),
        'Green Treefrog',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Scientific Name (Binomial) *'),
        'Dryophytes cinereus',
      );
      await tester.tap(find.text('Save Species'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 150)),
      );
      await tester.pump();

      expect(createdUuid, isNotNull);
      final saved = await tester.runAsync(
        () => SpeciesRepository(db).getByUuid(createdUuid!),
      );
      expect(saved?.scientificName, 'Dryophytes cinereus');

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('Full UI E2E: Library -> Workspace Run Analysis -> Jump List',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final wavFile = File(p.join(tempDir.path, 'e2e_pond.wav'));
      await tester.runAsync(() => wavFile.writeAsBytes(_e2eWavBytes()));

      final speciesRepo = SpeciesRepository(db);
      final recRepo = RecordingRepository(db);
      await tester.runAsync(() async {
        await seedStarterSpeciesIfEmpty(speciesRepo);
        await recRepo.addRecording(
          title: 'Pond E2E Recording',
          sourceFilePath: wavFile.path,
          fileName: 'e2e_pond.wav',
          fileFormat: 'wav',
          fileSizeBytes: await wavFile.length(),
          sampleRateHz: 16000,
          channels: 1,
          durationMs: 4000,
        );
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appStoragePathsProvider.overrideWithValue(storage),
            appDatabaseProvider.overrideWithValue(db),
            audioAnalysisPortProvider.overrideWithValue(
              MockAudioAnalysisAdapter(simulatedDelay: Duration.zero),
            ),
          ],
          child: const FroggyCallsApp(),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 140)),
      );
      await tester.pump();

      expect(find.text('Pond E2E Recording'), findsOneWidget);

      // Click Workspace button on the recording card to open it in Workspace.
      await tester.tap(find.widgetWithText(FilledButton, 'Workspace'));
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }

      // Run Mock Analysis.
      await tester.tap(find.text('Run Analysis'));
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(find.text('UNKNOWN_FROG'), findsOneWidget);
      expect(find.text('Gray Treefrog'), findsOneWidget);

      // Navigate to Species Guide and verify starter catalog renders.
      await tester.tap(find.text('Species'));
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.text('American Bullfrog'), findsWidgets);
      expect(find.textContaining('Species Audio Library'), findsOneWidget);
      expect(find.text('Sample Library'), findsOneWidget);

      // Verify status color semantics (Confirmed=green, Suggested=yellow, Unknown=orange, Rejected=red).
      expect(
        detectionStatusColor('confirmed', speciesUuid: 'sp-1'),
        const Color(0xFF15803D),
      );
      expect(
        detectionStatusColor('suggested', speciesUuid: 'sp-1'),
        const Color(0xFFCA8A04),
      );
      expect(
        detectionStatusColor('unknown_frog', speciesUuid: null),
        const Color(0xFFEA580C),
      );
      expect(
        detectionStatusColor('rejected', speciesUuid: 'sp-1'),
        const Color(0xFFDC2626),
      );

      // Verify scientific names are rendered in italics.
      final sciText = tester.widget<Text>(
        find.text('Lithobates catesbeianus').first,
      );
      expect(sciText.style?.fontStyle, FontStyle.italic);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
    });
  });
}
