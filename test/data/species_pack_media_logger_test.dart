import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:froggy_calls/core/logging/app_logger.dart';
import 'package:froggy_calls/core/storage/app_storage_paths.dart';
import 'package:froggy_calls/data/database/app_database.dart';
import 'package:froggy_calls/data/media_store/media_store.dart';
import 'package:froggy_calls/data/repositories/recording_repository.dart';
import 'package:froggy_calls/data/repositories/species_repository.dart';
import 'package:froggy_calls/data/species_pack/species_pack_service.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tempDir;
  late AppStoragePaths paths;
  late AppDatabase db;
  late SpeciesRepository speciesRepo;
  late RecordingRepository recordingRepo;
  late MediaStore mediaStore;
  late SpeciesPackService packService;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('froggy_ws3b_');
    paths = await AppStoragePaths.initialize(overrideRootDir: tempDir);
    db = AppDatabase.forTesting(NativeDatabase.memory());
    speciesRepo = SpeciesRepository(db);
    recordingRepo = RecordingRepository(db);
    mediaStore = MediaStore(paths);
    packService = SpeciesPackService(
      speciesRepo: speciesRepo,
      mediaStore: mediaStore,
    );
  });

  tearDown(() async {
    await db.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('AppLogger rotation', () {
    test('writes logs and rotates files when maxFileSizeBytes exceeded',
        () async {
      final logger =
          AppLogger(paths, maxFileSizeBytes: 120, maxRotatedFiles: 2);
      logger.info('First log entry with enough text to exceed threshold soon');
      logger.warning('Second log entry triggering rotation cleanly');
      logger.error('Third log entry after rotation', error: StateError('test'));
      await logger.flush();

      expect(await logger.currentLogFile.exists(), isTrue);
      final rotated1 = File(p.join(paths.logsDir.path, 'froggy_calls.log.1'));
      expect(await rotated1.exists(), isTrue);
      final content = await logger.currentLogFile.readAsString();
      expect(content, contains('[ERROR]'));
    });
  });

  group('MediaStore & Workspace Backup', () {
    test('imports valid media, blocks bad formats, and creates workspace zip',
        () async {
      final samplePhoto = File(p.join(tempDir.path, 'source_frog.jpg'));
      await samplePhoto.writeAsBytes([0xFF, 0xD8, 0xFF, 0xE0]);

      final badDoc = File(p.join(tempDir.path, 'notes.exe'));
      await badDoc.writeAsBytes([1, 2, 3]);

      final relPath = await mediaStore.importPhotoFile(
        samplePhoto,
        speciesUuid: 'sp-001',
      );
      expect(relPath, 'photos/sp-001_photo.jpg');
      expect(await mediaStore.resolveFile(relPath).exists(), isTrue);

      await expectLater(
        () => mediaStore.importPhotoFile(badDoc, speciesUuid: 'sp-001'),
        throwsA(isA<UnsupportedMediaFormatException>()),
      );

      // Create dummy sqlite file on disk so backup includes both db & media.
      await paths.databaseFile.writeAsString('sqlite-placeholder');
      final backupZip = File(p.join(tempDir.path, 'backup.zip'));
      await mediaStore.exportWorkspaceBackupZip(backupZip, db);
      expect(await backupZip.exists(), isTrue);

      final decoded = ZipDecoder().decodeBytes(await backupZip.readAsBytes());
      final names = decoded.map((f) => f.name).toSet();
      expect(names, contains('froggy_calls.sqlite'));
      expect(names, contains('media/photos/sp-001_photo.jpg'));
    });

    test(
        'persists imported library recording locally even after original file is deleted',
        () async {
      final externalAudio = File(p.join(tempDir.path, 'original_field.wav'));
      await externalAudio.writeAsBytes([0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0]);

      final managed = await mediaStore.importLibraryRecordingFile(
        externalAudio,
        recordingUuid: 'rec-persist-001',
      );
      expect(await managed.exists(), isTrue);

      // Delete original external file; managed local copy persists intact.
      await externalAudio.delete();
      expect(await externalAudio.exists(), isFalse);
      expect(await managed.exists(), isTrue);

      // Deleting owned managed recording removes it, while external paths are safe.
      final unrelatedFile = File(p.join(tempDir.path, 'keep_me.wav'));
      await unrelatedFile.writeAsBytes([1, 2, 3, 4]);
      await mediaStore.deleteManagedRecordingFileIfOwned(unrelatedFile.path);
      expect(await unrelatedFile.exists(), isTrue);

      await mediaStore.deleteManagedRecordingFileIfOwned(managed.path);
      expect(await managed.exists(), isFalse);
    });
  });

  group('SpeciesPackService (.frogpack.zip & CSV)', () {
    test('imports .frogpack.zip, resolves conflicts, and exports round-trip',
        () async {
      // Seed an existing species to verify conflict counts and syncStatus.
      final existingUuid = await speciesRepo.createSpecies(
        commonName: 'Local Bullfrog',
        scientificName: 'Lithobates catesbeianus',
        gbifTaxonKey: 2427091,
      );
      final seeded = await speciesRepo.getByUuid(existingUuid);
      expect(seeded!.syncStatus, 'local_only');

      // Build a .frogpack.zip with 1 new species, 1 conflict, and 1 missing-media warning.
      final archive = Archive();
      final manifestStr = jsonEncode({
        'spec_version': '1.0',
        'pack_id': 'pack-tx-001',
        'name': 'Texas Test Pack',
        'author': 'Dr. Field',
        'license': 'CC-BY-4.0',
        'created_at': '2026-12-04T00:00:00Z',
        'species_count': 2,
      });
      final speciesStr = jsonEncode({
        'spec_version': '1.0',
        'species': [
          {
            'species_uuid': '550e8400-e29b-41d4-a716-446655440999',
            'scientific_name': 'Dryophytes versicolor',
            'common_names': ['Gray Treefrog', 'Eastern Gray Treefrog'],
            'family': 'Hylidae',
            'external_ids': {'gbif_taxon_key': '2427545'},
            'call_profile': {
              'low_freq_hz': 1800,
              'high_freq_hz': 2600,
              'description': 'Musical trill',
            },
            'media': {
              'primary_photo': 'media/photos/gray.jpg',
            },
          },
          {
            'scientific_name': 'Lithobates catesbeianus',
            'common_names': ['American Bullfrog'],
            'family': 'Ranidae',
            'call_profile': {
              'low_freq_hz': 200,
              'high_freq_hz': 1400,
            },
            'media': {
              'primary_photo': 'media/photos/missing_bullfrog.jpg',
            },
          },
        ],
      });
      archive.addFile(
        ArchiveFile(
            'manifest.json', manifestStr.length, utf8.encode(manifestStr)),
      );
      archive.addFile(
        ArchiveFile('species.json', speciesStr.length, utf8.encode(speciesStr)),
      );
      archive.addFile(
        ArchiveFile('media/photos/gray.jpg', 4, [0xFF, 0xD8, 0xFF, 0xE0]),
      );

      final packFile = File(p.join(tempDir.path, 'texas_test.frogpack.zip'));
      await packFile.writeAsBytes(ZipEncoder().encode(archive));

      final preview = await packService.previewFile(packFile);
      expect(preview.newCount, 1);
      expect(preview.existingMatchCount, 1);
      expect(preview.warnings.length, 1);
      expect(preview.warnings.first.message, contains('missing_bullfrog.jpg'));

      final result = await packService.commitImport(
        preview: preview,
        strategy: SpeciesMergeStrategy.updateEmptyOnly,
      );
      expect(result.insertedCount, 1);
      expect(result.updatedCount, 1);
      expect(result.skippedCount, 0);

      final gray = await speciesRepo.findMatch(
        scientificName: 'Dryophytes versicolor',
      );
      expect(gray, isNotNull);
      expect(gray!.referencePhotoRelPath, isNotNull);
      expect(
        await mediaStore.resolveFile(gray.referencePhotoRelPath!).exists(),
        isTrue,
      );

      final bullfrog = await speciesRepo.getByUuid(existingUuid);
      expect(bullfrog!.taxonomicFamily, 'Ranidae');
      expect(bullfrog.commonName, 'Local Bullfrog');

      // Round-trip export
      final exportedFile = File(p.join(tempDir.path, 'exported.frogpack.zip'));
      final allSpecies = await speciesRepo.getSpeciesList();
      await packService.exportFrogPackZip(
        destinationFile: exportedFile,
        species: allSpecies,
        packName: 'Roundtrip Export',
        author: 'Biologist',
      );
      final rePreview = await packService.previewFile(exportedFile);
      expect(rePreview.entries.length, 2);
      expect(rePreview.existingMatchCount, 2);
    });

    test('parses standalone species_template.csv format and skips bad rows',
        () async {
      final csvFile = File(p.join(tempDir.path, 'species.csv'));
      await csvFile.writeAsString(
        'species_uuid,scientific_name,common_name,family,gbif_taxon_key,amphibiaweb_id,low_freq_hz,high_freq_hz,call_description,habitat_notes,region,photo_path,exemplar_audio_path,source,license\n'
        ',Pseudacris crucifer,Spring Peeper,Hylidae,2427646,1022,2500,3500,High peep,Wetlands,North America,,,template,CC-BY-4.0\n'
        ',Bad Frog,Broken Freq,Hylidae,,,3000,1000,Invalid bounds,,,,,\n',
      );

      final preview = await packService.previewFile(csvFile);
      expect(preview.sourceFormat, 'csv');
      expect(preview.entries.length, 1);
      expect(preview.entries.single.scientificName, 'Pseudacris crucifer');
      expect(preview.warnings.length, 1);
      expect(preview.warnings.single.rowNumber, 3);
    });

    test('recording default syncStatus is local_only and ogg is accepted',
        () async {
      final recId = await recordingRepo.addRecording(
        title: 'Ogg Pond',
        sourceFilePath: r'C:\Field\pond.ogg',
        fileName: 'pond.ogg',
        fileFormat: 'ogg',
        fileSizeBytes: 1024,
      );
      final rec = await recordingRepo.getRecording(recId);
      expect(rec!.syncStatus, 'local_only');
      expect(rec.isLocationSensitive, isTrue);
    });
  });
}
