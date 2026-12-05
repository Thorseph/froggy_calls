import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:csv/csv.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../core/storage/app_storage_paths.dart';
import '../database/app_database.dart';
import '../media_store/media_store.dart';
import '../repositories/species_repository.dart';
import 'species_pack_models.dart';

/// Parses, validates, imports, and exports `.frogpack.zip` archives and
/// `species.csv` templates per `docs/developer/SPECIES_PACK_SPEC.md`.
class SpeciesPackService {
  SpeciesPackService({
    required SpeciesRepository speciesRepo,
    required MediaStore mediaStore,
    Uuid? uuid,
  })  : _speciesRepo = speciesRepo,
        _mediaStore = mediaStore,
        _uuid = uuid ?? const Uuid();

  final SpeciesRepository _speciesRepo;
  final MediaStore _mediaStore;
  final Uuid _uuid;

  /// Parses and validates a `.frogpack.zip` or `.csv` file off the main UI
  /// thread, then checks taxonomic matches against the local SQLite catalog.
  Future<SpeciesPackImportPreview> previewFile(File file) async {
    if (!await file.exists()) {
      throw FileSystemException('Species Pack file not found.', file.path);
    }
    final bytes = await file.readAsBytes();
    final ext = p.extension(file.path).toLowerCase();
    final fileName = p.basename(file.path);

    final parsed = await Isolate.run(() {
      if (ext == '.zip') {
        return _parseZipBytesInIsolate(bytes, fileName);
      } else if (ext == '.csv') {
        return _parseCsvBytesInIsolate(bytes, fileName);
      }
      throw SpeciesPackFormatException(
        'Unsupported pack file "$fileName". Expected .frogpack.zip or .csv.',
      );
    });

    var newCount = 0;
    var matchCount = 0;
    var archivedMatchCount = 0;

    for (final entry in parsed.entries) {
      final existing = await _speciesRepo.findMatch(
        speciesUuid: entry.speciesUuid,
        scientificName: entry.scientificName,
        gbifTaxonKey: entry.gbifTaxonKey,
        amphibiaWebId: entry.amphibiaWebId,
      );
      if (existing == null) {
        newCount++;
      } else {
        matchCount++;
        if (existing.isArchived) {
          archivedMatchCount++;
        }
      }
    }

    return SpeciesPackImportPreview(
      sourceFormat: parsed.sourceFormat,
      manifest: parsed.manifest,
      entries: parsed.entries,
      newCount: newCount,
      existingMatchCount: matchCount,
      archivedMatchCount: archivedMatchCount,
      warnings: parsed.warnings,
      mediaBytesByArchivePath: parsed.mediaBytesByArchivePath,
    );
  }

  /// Applies a validated [preview] into SQLite + managed `media/`.
  Future<SpeciesPackImportResult> commitImport({
    required SpeciesPackImportPreview preview,
    required SpeciesMergeStrategy strategy,
    ArchivedSpeciesHandling archivedHandling =
        ArchivedSpeciesHandling.keepArchived,
  }) async {
    var inserted = 0;
    var updated = 0;
    var skipped = 0;
    final runtimeWarnings = List<SpeciesPackWarning>.from(preview.warnings);

    for (final entry in preview.entries) {
      final existing = await _speciesRepo.findMatch(
        speciesUuid: entry.speciesUuid,
        scientificName: entry.scientificName,
        gbifTaxonKey: entry.gbifTaxonKey,
        amphibiaWebId: entry.amphibiaWebId,
      );

      final targetUuid =
          existing?.speciesUuid ?? entry.speciesUuid ?? _uuid.v4();

      // Copy validated media files into managed `media/` only if the record
      // will actually be inserted or updated.
      final willWriteRecord =
          existing == null || strategy != SpeciesMergeStrategy.skipExisting;

      String? storedPhotoRel;
      String? storedAudioRel;
      if (willWriteRecord) {
        storedPhotoRel = await _storePackMediaIfPresent(
          archivePath: entry.primaryPhotoPath,
          speciesUuid: targetUuid,
          isPhoto: true,
          mediaBytesByArchivePath: preview.mediaBytesByArchivePath,
          warnings: runtimeWarnings,
        );
        storedAudioRel = await _storePackMediaIfPresent(
          archivePath: entry.referenceAudioPath,
          speciesUuid: targetUuid,
          isPhoto: false,
          mediaBytesByArchivePath: preview.mediaBytesByArchivePath,
          warnings: runtimeWarnings,
        );
      }

      final habitatJoined = _mergeHabitatAndRegions(
        habitatNotes: entry.habitatNotes,
        regions: entry.regions,
      );
      final alternateNamesJson = entry.commonNames.length > 1
          ? jsonEncode(entry.commonNames.sublist(1))
          : '[]';

      final outcome = await _speciesRepo.upsertFromPack(
        speciesUuid: targetUuid,
        commonName: entry.primaryCommonName,
        alternateNamesJson: alternateNamesJson,
        scientificName: entry.scientificName,
        taxonomicFamily: entry.family,
        gbifTaxonKey: entry.gbifTaxonKey,
        amphibiaWebId: entry.amphibiaWebId,
        minFreqHz: entry.lowFreqHz,
        maxFreqHz: entry.highFreqHz,
        callDescription: entry.callDescription,
        habitatAndRegionNotes: habitatJoined,
        provenanceNotes: entry.provenanceAuthor != null
            ? 'Pack: ${preview.manifest.name} (${entry.provenanceAuthor})'
            : 'Pack: ${preview.manifest.name}',
        license: entry.license,
        referencePhotoRelPath: storedPhotoRel,
        referenceAudioRelPath: storedAudioRel,
        strategy: strategy,
      );

      if (existing != null &&
          existing.isArchived &&
          strategy != SpeciesMergeStrategy.skipExisting &&
          archivedHandling == ArchivedSpeciesHandling.unarchive) {
        await _speciesRepo.restoreSpecies(existing.speciesUuid);
      }

      switch (outcome) {
        case SpeciesUpsertOutcome.inserted:
          inserted++;
        case SpeciesUpsertOutcome.updated:
          updated++;
        case SpeciesUpsertOutcome.skipped:
          skipped++;
      }
    }

    await _speciesRepo.logPackImport(
      packName: preview.manifest.name,
      packVersion: preview.manifest.specVersion,
      sourceFormat: preview.sourceFormat,
      author: preview.manifest.author,
      license: preview.manifest.license,
      mergeStrategy: strategy.wireValue,
      insertedCount: inserted,
      updatedCount: updated,
      skippedCount: skipped,
    );

    return SpeciesPackImportResult(
      insertedCount: inserted,
      updatedCount: updated,
      skippedCount: skipped,
      warnings: runtimeWarnings,
    );
  }

  /// Exports [species] and their managed `media/` assets to a `.frogpack.zip`
  /// file on a background Dart Isolate.
  Future<File> exportFrogPackZip({
    required File destinationFile,
    required List<SpeciesProfile> species,
    required String packName,
    required String author,
    String? description,
    String? institution,
    List<String> regionCodes = const [],
    String license = 'CC-BY-4.0',
  }) async {
    final packId = _uuid.v4();
    final createdAt = DateTime.now().toUtc().toIso8601String();
    final manifest = SpeciesPackManifest(
      specVersion: '1.0',
      packId: packId,
      name: packName.trim(),
      description: description?.trim(),
      regionCodes: regionCodes,
      author: author.trim(),
      institution: institution?.trim(),
      license: license.trim(),
      createdAt: createdAt,
      speciesCount: species.length,
    );

    // Resolve and read existing media bytes safely on host before Isolate zip.
    final mediaFiles = <String, Uint8List>{};
    final speciesJsonItems = <Map<String, dynamic>>[];
    final csvRows = <List<dynamic>>[
      [
        'species_uuid',
        'scientific_name',
        'common_name',
        'family',
        'gbif_taxon_key',
        'amphibiaweb_id',
        'low_freq_hz',
        'high_freq_hz',
        'call_description',
        'habitat_notes',
        'region',
        'photo_path',
        'exemplar_audio_path',
        'source',
        'license',
      ],
    ];

    for (final s in species) {
      String? packPhotoPath;
      if (s.referencePhotoRelPath != null &&
          s.referencePhotoRelPath!.trim().isNotEmpty) {
        try {
          final file = _mediaStore.resolveFile(s.referencePhotoRelPath!);
          if (await file.exists()) {
            packPhotoPath =
                '${AppStoragePaths.mediaFolderName}/${s.referencePhotoRelPath!.replaceAll('\\', '/')}';
            mediaFiles[packPhotoPath] = await file.readAsBytes();
          }
        } catch (_) {}
      }

      String? packAudioPath;
      if (s.referenceAudioRelPath != null &&
          s.referenceAudioRelPath!.trim().isNotEmpty) {
        try {
          final file = _mediaStore.resolveFile(s.referenceAudioRelPath!);
          if (await file.exists()) {
            packAudioPath =
                '${AppStoragePaths.mediaFolderName}/${s.referenceAudioRelPath!.replaceAll('\\', '/')}';
            mediaFiles[packAudioPath] = await file.readAsBytes();
          }
        } catch (_) {}
      }

      final altNames = _decodeStringList(s.alternateNamesJson);
      final commonNames = [s.commonName, ...altNames];

      speciesJsonItems.add({
        'species_uuid': s.speciesUuid,
        'scientific_name': s.scientificName,
        'common_names': commonNames,
        if (s.taxonomicFamily != null) 'family': s.taxonomicFamily,
        'external_ids': {
          if (s.gbifTaxonKey != null) 'gbif_taxon_key': '${s.gbifTaxonKey}',
          if (s.amphibiaWebId != null) 'amphibiaweb_id': s.amphibiaWebId,
        },
        'call_profile': {
          if (s.minFreqHz != null) 'low_freq_hz': s.minFreqHz!.round(),
          if (s.maxFreqHz != null) 'high_freq_hz': s.maxFreqHz!.round(),
          if (s.callDescription != null) 'description': s.callDescription,
        },
        'geolocation': {
          'regions': regionCodes,
          if (s.habitatAndRegionNotes != null)
            'habitat_notes': s.habitatAndRegionNotes,
        },
        'media': {
          if (packPhotoPath != null) 'primary_photo': packPhotoPath,
          if (packAudioPath != null) 'reference_audio': packAudioPath,
        },
        'provenance': {
          'source': 'froggy_calls_export',
          'author': author,
          'updated_at': s.updatedAt.toUtc().toIso8601String(),
        },
      });

      csvRows.add([
        s.speciesUuid,
        s.scientificName,
        s.commonName,
        s.taxonomicFamily ?? '',
        s.gbifTaxonKey?.toString() ?? '',
        s.amphibiaWebId ?? '',
        s.minFreqHz?.round().toString() ?? '',
        s.maxFreqHz?.round().toString() ?? '',
        s.callDescription ?? '',
        s.habitatAndRegionNotes ?? '',
        regionCodes.join('; '),
        packPhotoPath ?? '',
        packAudioPath ?? '',
        'froggy_calls_export',
        s.license,
      ]);
    }

    final manifestJsonStr =
        const JsonEncoder.withIndent('  ').convert(manifest.toJson());
    final speciesJsonStr = const JsonEncoder.withIndent('  ').convert({
      'spec_version': '1.0',
      'species': speciesJsonItems,
    });
    final csvStr = Csv(autoDetect: false).encode(csvRows);

    await destinationFile.parent.create(recursive: true);
    final zippedBytes = await Isolate.run(() {
      final archive = Archive();
      _addUtf8File(archive, 'manifest.json', manifestJsonStr);
      _addUtf8File(archive, 'species.json', speciesJsonStr);
      _addUtf8File(archive, 'species.csv', csvStr);
      for (final entry in mediaFiles.entries) {
        archive
            .addFile(ArchiveFile(entry.key, entry.value.length, entry.value));
      }
      return Uint8List.fromList(ZipEncoder().encode(archive));
    });

    return destinationFile.writeAsBytes(zippedBytes, flush: true);
  }

  Future<String?> _storePackMediaIfPresent({
    required String? archivePath,
    required String speciesUuid,
    required bool isPhoto,
    required Map<String, Uint8List> mediaBytesByArchivePath,
    required List<SpeciesPackWarning> warnings,
  }) async {
    if (archivePath == null || archivePath.trim().isEmpty) return null;
    final normalized = _normalizeArchivePath(archivePath);
    if (normalized == null) {
      warnings.add(
        SpeciesPackWarning(
          message: 'Blocked unsafe media path "$archivePath".',
        ),
      );
      return null;
    }

    final bytes = mediaBytesByArchivePath[normalized];
    if (bytes == null) {
      warnings.add(
        SpeciesPackWarning(
          message: 'Missing media file "$archivePath" inside archive.',
        ),
      );
      return null;
    }

    final ext = p.extension(normalized).toLowerCase().replaceFirst('.', '');
    final allowed = isPhoto
        ? kSupportedPhotoExtensions
        : kSupportedReferenceAudioExtensions;
    if (!allowed.contains(ext)) {
      warnings.add(
        SpeciesPackWarning(
          message: 'Unsupported media format "$archivePath"; skipped asset.',
        ),
      );
      return null;
    }

    final destRelPath = isPhoto
        ? 'photos/${speciesUuid}_photo.$ext'
        : 'reference_audio/${speciesUuid}_call.$ext';
    await _mediaStore.saveMediaBytes(relativePath: destRelPath, bytes: bytes);
    return destRelPath;
  }

  List<String> _decodeStringList(String jsonStr) {
    try {
      final decoded = jsonDecode(jsonStr);
      if (decoded is List) {
        return decoded.map((e) => e.toString()).toList();
      }
    } catch (_) {}
    return const [];
  }

  String? _mergeHabitatAndRegions({
    String? habitatNotes,
    required List<String> regions,
  }) {
    final hasHabitat = habitatNotes != null && habitatNotes.trim().isNotEmpty;
    final hasRegions = regions.isNotEmpty;
    if (!hasHabitat && !hasRegions) return null;
    if (hasHabitat && !hasRegions) return habitatNotes.trim();
    if (!hasHabitat && hasRegions) return 'Regions: ${regions.join(', ')}';
    return '${habitatNotes!.trim()} (Regions: ${regions.join(', ')})';
  }
}

void _addUtf8File(Archive archive, String name, String contents) {
  final bytes = utf8.encode(contents);
  archive.addFile(ArchiveFile(name, bytes.length, bytes));
}

class _ParsedPackPayload {
  const _ParsedPackPayload({
    required this.sourceFormat,
    required this.manifest,
    required this.entries,
    required this.warnings,
    required this.mediaBytesByArchivePath,
  });

  final String sourceFormat;
  final SpeciesPackManifest manifest;
  final List<SpeciesPackEntry> entries;
  final List<SpeciesPackWarning> warnings;
  final Map<String, Uint8List> mediaBytesByArchivePath;
}

_ParsedPackPayload _parseZipBytesInIsolate(Uint8List bytes, String fileName) {
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes);
  } catch (e) {
    throw SpeciesPackFormatException('Corrupted ZIP archive "$fileName": $e');
  }

  final fileByPath = <String, ArchiveFile>{};
  final mediaBytes = <String, Uint8List>{};
  final warnings = <SpeciesPackWarning>[];

  for (final file in archive) {
    if (!file.isFile) continue;
    final normalized = _normalizeArchivePath(file.name);
    if (normalized == null) {
      warnings.add(
        SpeciesPackWarning(
          message: 'Blocked unsafe archive path "${file.name}".',
        ),
      );
      continue;
    }
    fileByPath[normalized] = file;
    if (normalized.startsWith('media/')) {
      mediaBytes[normalized] = Uint8List.fromList(file.readBytes() ?? const []);
    }
  }

  final manifestFile = fileByPath['manifest.json'];
  if (manifestFile == null) {
    throw const SpeciesPackFormatException(
      'Missing required manifest.json at archive root.',
    );
  }

  final Map<String, dynamic> manifestJson;
  try {
    manifestJson = jsonDecode(
      utf8.decode(manifestFile.readBytes() ?? const []),
    ) as Map<String, dynamic>;
  } catch (e) {
    throw SpeciesPackFormatException('Invalid manifest.json: $e');
  }

  final manifest = SpeciesPackManifest.fromJson(manifestJson);
  if (manifest.specVersion.isEmpty) {
    throw const SpeciesPackFormatException(
      'manifest.json is missing required "spec_version".',
    );
  }
  final major = manifest.specVersion.split('.').first;
  if (major != '1') {
    throw SpeciesPackFormatException(
      'Unsupported Species Pack spec_version "${manifest.specVersion}". '
      'Please upgrade Froggy Calls.',
    );
  }

  // Precedence rule: species.json takes priority over species.csv.
  final speciesJsonFile = fileByPath['species.json'];
  if (speciesJsonFile != null) {
    final entries = _parseSpeciesJson(
      utf8.decode(speciesJsonFile.readBytes() ?? const []),
      warnings: warnings,
      availableMedia: mediaBytes,
    );
    return _ParsedPackPayload(
      sourceFormat: 'frogpack_zip',
      manifest: manifest,
      entries: entries,
      warnings: warnings,
      mediaBytesByArchivePath: mediaBytes,
    );
  }

  final speciesCsvFile = fileByPath['species.csv'];
  if (speciesCsvFile != null) {
    final csvPayload = _parseCsvString(
      utf8.decode(speciesCsvFile.readBytes() ?? const []),
      fileName: manifest.name.isNotEmpty ? manifest.name : fileName,
      manifestOverride: manifest,
      availableMedia: mediaBytes,
      checkMissingMedia: true,
    );
    return _ParsedPackPayload(
      sourceFormat: 'frogpack_zip',
      manifest: manifest,
      entries: csvPayload.entries,
      warnings: [...warnings, ...csvPayload.warnings],
      mediaBytesByArchivePath: mediaBytes,
    );
  }

  throw const SpeciesPackFormatException(
    'Archive must contain species.json or species.csv.',
  );
}

_ParsedPackPayload _parseCsvBytesInIsolate(Uint8List bytes, String fileName) {
  final raw = utf8.decode(bytes, allowMalformed: true);
  return _parseCsvString(raw, fileName: fileName);
}

List<SpeciesPackEntry> _parseSpeciesJson(
  String rawJson, {
  required List<SpeciesPackWarning> warnings,
  required Map<String, Uint8List> availableMedia,
}) {
  final dynamic decoded;
  try {
    decoded = jsonDecode(rawJson);
  } catch (e) {
    throw SpeciesPackFormatException('Invalid species.json: $e');
  }

  if (decoded is! Map<String, dynamic> || decoded['species'] is! List) {
    throw const SpeciesPackFormatException(
      'species.json must contain a top-level "species" list.',
    );
  }

  final rawList = decoded['species'] as List;
  final entries = <SpeciesPackEntry>[];

  for (var i = 0; i < rawList.length; i++) {
    final rowNum = i + 1;
    final item = rawList[i];
    if (item is! Map<String, dynamic>) {
      warnings.add(
        SpeciesPackWarning(
          rowNumber: rowNum,
          message: 'Entry is not a JSON object; skipped.',
          isFatalRow: true,
        ),
      );
      continue;
    }

    final sci = (item['scientific_name'] as String?)?.trim() ?? '';
    if (sci.isEmpty) {
      warnings.add(
        SpeciesPackWarning(
          rowNumber: rowNum,
          message: 'Missing required scientific_name; skipped.',
          isFatalRow: true,
        ),
      );
      continue;
    }

    final commonNames = <String>[];
    final rawCommon = item['common_names'];
    if (rawCommon is List) {
      commonNames.addAll(
        rawCommon.map((e) => e.toString().trim()).where((e) => e.isNotEmpty),
      );
    } else if (item['common_name'] is String &&
        (item['common_name'] as String).trim().isNotEmpty) {
      commonNames.add((item['common_name'] as String).trim());
    }

    final extIds = item['external_ids'] as Map<String, dynamic>?;
    final gbifRaw = extIds?['gbif_taxon_key'] ?? item['gbif_taxon_key'];
    final gbif = gbifRaw is num
        ? gbifRaw.toInt()
        : int.tryParse(gbifRaw?.toString().trim() ?? '');
    final awId = (extIds?['amphibiaweb_id'] ?? item['amphibiaweb_id'])
        ?.toString()
        .trim();

    final callProfile = item['call_profile'] as Map<String, dynamic>?;
    final lowHz = (callProfile?['low_freq_hz'] as num?)?.toDouble();
    final highHz = (callProfile?['high_freq_hz'] as num?)?.toDouble();
    if (lowHz != null && highHz != null && lowHz >= highHz) {
      warnings.add(
        SpeciesPackWarning(
          rowNumber: rowNum,
          message:
              'Invalid frequency range ($lowHz >= $highHz Hz) for "$sci"; skipped.',
          isFatalRow: true,
        ),
      );
      continue;
    }

    final geo = item['geolocation'] as Map<String, dynamic>?;
    final regionsRaw = geo?['regions'];
    final regions = regionsRaw is List
        ? regionsRaw
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList()
        : const <String>[];

    final media = item['media'] as Map<String, dynamic>?;
    final photoPath = _validateReferencedArchiveMedia(
      (media?['primary_photo'] as String?)?.trim(),
      rowNum: rowNum,
      warnings: warnings,
      availableMedia: availableMedia,
    );
    final audioPath = _validateReferencedArchiveMedia(
      (media?['reference_audio'] as String?)?.trim(),
      rowNum: rowNum,
      warnings: warnings,
      availableMedia: availableMedia,
    );

    final provenance = item['provenance'] as Map<String, dynamic>?;

    entries.add(
      SpeciesPackEntry(
        speciesUuid: (item['species_uuid'] as String?)?.trim(),
        scientificName: sci,
        commonNames: commonNames,
        family: (item['family'] as String?)?.trim(),
        gbifTaxonKey: gbif,
        amphibiaWebId: (awId != null && awId.isNotEmpty) ? awId : null,
        lowFreqHz: lowHz,
        highFreqHz: highHz,
        callDescription: (callProfile?['description'] as String?)?.trim(),
        regions: regions,
        habitatNotes: (geo?['habitat_notes'] as String?)?.trim(),
        primaryPhotoPath: photoPath,
        referenceAudioPath: audioPath,
        provenanceSource: (provenance?['source'] as String?)?.trim(),
        provenanceAuthor: (provenance?['author'] as String?)?.trim(),
        license: (item['license'] as String?)?.trim() ?? 'CC-BY-4.0',
      ),
    );
  }

  return entries;
}

_ParsedPackPayload _parseCsvString(
  String rawCsv, {
  required String fileName,
  SpeciesPackManifest? manifestOverride,
  Map<String, Uint8List> availableMedia = const {},
  bool checkMissingMedia = false,
}) {
  final cleaned = rawCsv.startsWith('\uFEFF') ? rawCsv.substring(1) : rawCsv;
  final rows = Csv(autoDetect: false).decode(cleaned);
  if (rows.isEmpty) {
    throw const SpeciesPackFormatException('CSV file is empty.');
  }

  final headers =
      rows.first.map((h) => h.toString().trim().toLowerCase()).toList();
  final indexByCol = <String, int>{};
  for (var i = 0; i < headers.length; i++) {
    indexByCol[headers[i]] = i;
  }

  if (!indexByCol.containsKey('scientific_name')) {
    throw const SpeciesPackFormatException(
      'CSV header is missing required "scientific_name" column.',
    );
  }

  String? cell(List<dynamic> row, List<String> aliases) {
    for (final name in aliases) {
      final idx = indexByCol[name];
      if (idx != null && idx < row.length) {
        final v = row[idx].toString().trim();
        if (v.isNotEmpty) return v;
      }
    }
    return null;
  }

  final warnings = <SpeciesPackWarning>[];
  final entries = <SpeciesPackEntry>[];

  for (var r = 1; r < rows.length; r++) {
    final rowNumber = r + 1;
    final row = rows[r];
    if (row.every((c) => c.toString().trim().isEmpty)) continue;

    final sci = cell(row, ['scientific_name']);
    if (sci == null) {
      warnings.add(
        SpeciesPackWarning(
          rowNumber: rowNumber,
          message: 'Missing required scientific_name; row skipped.',
          isFatalRow: true,
        ),
      );
      continue;
    }

    final commonRaw = cell(row, ['common_names', 'common_name']);
    final commonNames = commonRaw == null
        ? const <String>[]
        : commonRaw
            .split(';')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();

    final lowStr = cell(row, ['low_freq_hz']);
    final highStr = cell(row, ['high_freq_hz']);
    final lowHz = lowStr != null ? double.tryParse(lowStr) : null;
    final highHz = highStr != null ? double.tryParse(highStr) : null;
    if ((lowStr != null && lowHz == null) ||
        (highStr != null && highHz == null)) {
      warnings.add(
        SpeciesPackWarning(
          rowNumber: rowNumber,
          message: 'Non-numeric frequency bound for "$sci"; row skipped.',
          isFatalRow: true,
        ),
      );
      continue;
    }
    if (lowHz != null && highHz != null && lowHz >= highHz) {
      warnings.add(
        SpeciesPackWarning(
          rowNumber: rowNumber,
          message:
              'Invalid frequency range ($lowHz >= $highHz Hz) for "$sci"; row skipped.',
          isFatalRow: true,
        ),
      );
      continue;
    }

    final regionsRaw = cell(row, ['regions', 'region']);
    final regions = regionsRaw == null
        ? const <String>[]
        : regionsRaw
            .split(';')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();

    final rawPhoto = cell(row, ['primary_photo', 'photo_path']);
    final rawAudio = cell(row, ['reference_audio', 'exemplar_audio_path']);

    final photoPath = checkMissingMedia
        ? _validateReferencedArchiveMedia(
            rawPhoto,
            rowNum: rowNumber,
            warnings: warnings,
            availableMedia: availableMedia,
          )
        : rawPhoto;
    final audioPath = checkMissingMedia
        ? _validateReferencedArchiveMedia(
            rawAudio,
            rowNum: rowNumber,
            warnings: warnings,
            availableMedia: availableMedia,
          )
        : rawAudio;

    final gbifRaw = cell(row, ['gbif_taxon_key']);

    entries.add(
      SpeciesPackEntry(
        speciesUuid: cell(row, ['species_uuid']),
        scientificName: sci,
        commonNames: commonNames,
        family: cell(row, ['family', 'taxonomic_family']),
        gbifTaxonKey: gbifRaw != null ? int.tryParse(gbifRaw) : null,
        amphibiaWebId: cell(row, ['amphibiaweb_id']),
        lowFreqHz: lowHz,
        highFreqHz: highHz,
        callDescription: cell(row, ['call_description']),
        regions: regions,
        habitatNotes: cell(row, ['habitat_notes']),
        primaryPhotoPath: photoPath,
        referenceAudioPath: audioPath,
        provenanceSource: cell(row, ['source']) ?? 'csv_import',
        license: cell(row, ['license']) ?? 'CC-BY-4.0',
      ),
    );
  }

  final manifest = manifestOverride ??
      SpeciesPackManifest(
        specVersion: '1.0',
        packId: fileName,
        name: fileName,
        author: 'CSV Import',
        license: 'CC-BY-4.0',
        createdAt: DateTime.now().toUtc().toIso8601String(),
        speciesCount: entries.length,
      );

  return _ParsedPackPayload(
    sourceFormat: 'csv',
    manifest: manifest,
    entries: entries,
    warnings: warnings,
    mediaBytesByArchivePath: availableMedia,
  );
}

String? _validateReferencedArchiveMedia(
  String? rawPath, {
  required int rowNum,
  required List<SpeciesPackWarning> warnings,
  required Map<String, Uint8List> availableMedia,
}) {
  if (rawPath == null || rawPath.isEmpty) return null;
  final normalized = _normalizeArchivePath(rawPath);
  if (normalized == null) {
    warnings.add(
      SpeciesPackWarning(
        rowNumber: rowNum,
        message: 'Blocked unsafe media path "$rawPath".',
      ),
    );
    return null;
  }
  if (!availableMedia.containsKey(normalized)) {
    warnings.add(
      SpeciesPackWarning(
        rowNumber: rowNum,
        message: 'Missing media file "$rawPath" inside archive.',
      ),
    );
    return null;
  }
  return normalized;
}

/// Normalizes an archive entry path and rejects `..`, leading slashes, or
/// Windows drive prefixes (`C:`).
String? _normalizeArchivePath(String rawPath) {
  final trimmed = rawPath.trim().replaceAll('\\', '/');
  if (trimmed.isEmpty ||
      trimmed.startsWith('/') ||
      RegExp(r'^[a-zA-Z]:').hasMatch(trimmed)) {
    return null;
  }
  final segments =
      trimmed.split('/').where((s) => s.isNotEmpty && s != '.').toList();
  if (segments.isEmpty || segments.any((s) => s == '..')) {
    return null;
  }
  return segments.join('/');
}
