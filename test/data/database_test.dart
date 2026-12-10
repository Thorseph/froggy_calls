import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:froggy_calls/core/storage/app_storage_paths.dart';
import 'package:froggy_calls/data/database/app_database.dart';
import 'package:froggy_calls/data/repositories/recording_repository.dart';
import 'package:froggy_calls/data/repositories/species_repository.dart';

void main() {
  late AppDatabase db;
  late SpeciesRepository speciesRepo;
  late RecordingRepository recordingRepo;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    speciesRepo = SpeciesRepository(db);
    recordingRepo = RecordingRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  group('AudioRecording validation', () {
    test('rejects recordings over the 512 MB v1.0 limit', () async {
      expect(
        () => recordingRepo.addRecording(
          title: 'Overnight Pond Raw',
          sourceFilePath: r'C:\FieldData\overnight.wav',
          fileName: 'overnight.wav',
          fileFormat: 'wav',
          fileSizeBytes: kMaxAudioFileSizeBytes + 1,
        ),
        throwsA(isA<AudioFileTooLargeException>()),
      );
    });

    test('rejects unsupported audio formats', () async {
      expect(
        () => recordingRepo.addRecording(
          title: 'Phone Memo',
          sourceFilePath: r'C:\FieldData\memo.m4a',
          fileName: 'memo.m4a',
          fileFormat: 'm4a',
          fileSizeBytes: 1024 * 1024,
        ),
        throwsA(isA<UnsupportedAudioFormatException>()),
      );
    });
  });

  group('Safe retirement & Promote-from-Unknown', () {
    test('blocks hard deletion of species linked to detections, allows archive',
        () async {
      final speciesId = await speciesRepo.createSpecies(
        commonName: 'Gray Treefrog',
        scientificName: 'Dryophytes versicolor',
        taxonomicFamily: 'Hylidae',
        minFreqHz: 1800,
        maxFreqHz: 2600,
      );

      final recordingId = await recordingRepo.addRecording(
        title: 'Marsh Survey 01',
        sourceFilePath: r'C:\FieldData\marsh_01.wav',
        fileName: 'marsh_01.wav',
        fileFormat: 'wav',
        fileSizeBytes: 42 * 1024 * 1024,
      );

      await recordingRepo.addDetection(
        recordingUuid: recordingId,
        speciesUuid: speciesId,
        labelStatus: 'confirmed',
        startMs: 1200,
        endMs: 3100,
        minFreqHz: 1900,
        maxFreqHz: 2500,
      );

      await expectLater(
        () => speciesRepo.deleteSpeciesIfUnused(speciesId),
        throwsA(isA<SpeciesInUseException>()),
      );

      await speciesRepo.archiveSpecies(speciesId);
      final archived = await speciesRepo.getByUuid(speciesId);
      expect(archived?.isArchived, isTrue);

      final activeList = await speciesRepo.watchSpecies().first;
      expect(activeList, isEmpty);
    });

    test('promotes UNKNOWN_FROG detection into a new species atomically',
        () async {
      final recordingId = await recordingRepo.addRecording(
        title: 'Wetland Dusk',
        sourceFilePath: r'C:\FieldData\dusk.flac',
        fileName: 'dusk.flac',
        fileFormat: 'flac',
        fileSizeBytes: 18 * 1024 * 1024,
      );

      final detectionId = await recordingRepo.addDetection(
        recordingUuid: recordingId,
        labelStatus: 'unknown_frog',
        startMs: 5000,
        endMs: 7400,
        minFreqHz: 2800,
        maxFreqHz: 3400,
      );

      final newSpeciesId = await speciesRepo.promoteDetectionToSpecies(
        detectionUuid: detectionId,
        commonName: 'Spring Peeper',
        scientificName: 'Pseudacris crucifer',
        taxonomicFamily: 'Hylidae',
        referenceAudioRelPath: 'audio/spring_peeper_clip.wav',
      );

      final created = await speciesRepo.getByUuid(newSpeciesId);
      expect(created, isNotNull);
      expect(created!.minFreqHz, 2800);
      expect(created.maxFreqHz, 3400);
      expect(created.referenceAudioRelPath, 'audio/spring_peeper_clip.wav');

      final detections =
          await recordingRepo.watchDetectionsForRecording(recordingId).first;
      expect(detections.single.speciesUuid, newSpeciesId);
      expect(detections.single.labelStatus, 'confirmed');

      // Promoted exemplar is also registered in SpeciesAudioSamples as featured.
      final samples = await speciesRepo.getAudioSamplesForSpecies(newSpeciesId);
      expect(samples.length, 1);
      expect(samples.single.isFeatured, isTrue);
      expect(samples.single.audioRelPath, 'audio/spring_peeper_clip.wav');
    });
  });

  group('Species Audio Sample Library', () {
    test(
        'auto-features first clip, switches featured snippet, and re-elects on delete',
        () async {
      final speciesId = await speciesRepo.createSpecies(
        commonName: 'Green Treefrog',
        scientificName: 'Dryophytes cinereus',
        taxonomicFamily: 'Hylidae',
      );

      final s1 = await speciesRepo.addAudioSample(
        speciesUuid: speciesId,
        audioRelPath: 'reference_audio/green_01.wav',
        label: 'Dusk Chorus Call',
        durationMs: 820,
      );
      var sp = await speciesRepo.getByUuid(speciesId);
      expect(sp!.referenceAudioRelPath, 'reference_audio/green_01.wav');

      final s2 = await speciesRepo.addAudioSample(
        speciesUuid: speciesId,
        audioRelPath: 'reference_audio/green_02.wav',
        label: 'Close-Up Solo Call',
        durationMs: 640,
        isFeatured: false,
      );
      var list = await speciesRepo.getAudioSamplesForSpecies(speciesId);
      expect(list.length, 2);
      expect(list.first.sampleUuid, s1);
      expect(list.first.isFeatured, isTrue);

      await speciesRepo.setFeaturedAudioSample(
        speciesUuid: speciesId,
        sampleUuid: s2,
      );
      sp = await speciesRepo.getByUuid(speciesId);
      expect(sp!.referenceAudioRelPath, 'reference_audio/green_02.wav');

      // Unstarring clears featured status without auto-promoting another clip.
      await speciesRepo.unfeatureAudioSamples(speciesId);
      sp = await speciesRepo.getByUuid(speciesId);
      expect(sp!.referenceAudioRelPath, isNull);
      list = await speciesRepo.getAudioSamplesForSpecies(speciesId);
      expect(list.any((s) => s.isFeatured), isFalse);

      // Re-star s2 then delete it -> promotes remaining s1.
      await speciesRepo.setFeaturedAudioSample(
        speciesUuid: speciesId,
        sampleUuid: s2,
      );
      await speciesRepo.deleteAudioSample(s2);
      list = await speciesRepo.getAudioSamplesForSpecies(speciesId);
      expect(list.length, 1);
      expect(list.single.sampleUuid, s1);
      expect(list.single.isFeatured, isTrue);
      sp = await speciesRepo.getByUuid(speciesId);
      expect(sp!.referenceAudioRelPath, 'reference_audio/green_01.wav');

      await speciesRepo.deleteAudioSample(s1);
      sp = await speciesRepo.getByUuid(speciesId);
      expect(sp!.referenceAudioRelPath, isNull);
    });
  });

  group('Species Pack deduplication & merge strategies', () {
    test('skipExisting, updateEmptyOnly, and overwrite follow spec rules',
        () async {
      await speciesRepo.createSpecies(
        commonName: 'American Bullfrog',
        scientificName: 'Lithobates catesbeianus',
        gbifTaxonKey: 2427091,
        callDescription: 'Local biologist note',
      );

      // 1. Skip existing (matched case-insensitively by scientific name)
      final skipOutcome = await speciesRepo.upsertFromPack(
        commonName: 'Bullfrog (Pack)',
        scientificName: '  lithobates   catesbeianus ',
        taxonomicFamily: 'Ranidae',
        callDescription: 'Pack description',
        strategy: SpeciesMergeStrategy.skipExisting,
      );
      expect(skipOutcome, SpeciesUpsertOutcome.skipped);

      // 2. Update empty fields only (fills family, keeps local callDescription)
      final fillOutcome = await speciesRepo.upsertFromPack(
        commonName: 'Bullfrog (Pack)',
        scientificName: 'Lithobates catesbeianus',
        taxonomicFamily: 'Ranidae',
        callDescription: 'Pack description',
        strategy: SpeciesMergeStrategy.updateEmptyOnly,
      );
      expect(fillOutcome, SpeciesUpsertOutcome.updated);

      var current = await speciesRepo.findMatch(gbifTaxonKey: 2427091);
      expect(current!.taxonomicFamily, 'Ranidae');
      expect(current.callDescription, 'Local biologist note');

      // 3. Overwrite (replaces local fields with incoming pack fields)
      final overwriteOutcome = await speciesRepo.upsertFromPack(
        commonName: 'Bullfrog (Updated)',
        scientificName: 'Lithobates catesbeianus',
        gbifTaxonKey: 2427091,
        taxonomicFamily: 'Ranidae',
        callDescription: 'Pack description',
        strategy: SpeciesMergeStrategy.overwrite,
      );
      expect(overwriteOutcome, SpeciesUpsertOutcome.updated);

      current = await speciesRepo.findMatch(gbifTaxonKey: 2427091);
      expect(current!.commonName, 'Bullfrog (Updated)');
      expect(current.callDescription, 'Pack description');
    });
  });

  group('AppStoragePaths media traversal guard', () {
    test('accepts safe relative paths and rejects traversal/absolute paths',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('froggy_test_');
      addTearDown(() => tempDir.delete(recursive: true));

      final paths = await AppStoragePaths.initialize(overrideRootDir: tempDir);
      final safeFile =
          paths.resolveSafeMediaPath('photos/dryophytes_versicolor.jpg');
      expect(safeFile.path.contains('media'), isTrue);

      expect(
        () => paths.resolveSafeMediaPath('../froggy_calls.sqlite'),
        throwsA(isA<UnsafeMediaPathException>()),
      );
      expect(
        () => paths.resolveSafeMediaPath(r'C:\Windows\System32\cmd.exe'),
        throwsA(isA<UnsafeMediaPathException>()),
      );
    });
  });
}
