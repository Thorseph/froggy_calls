import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../database/app_database.dart';

/// Conflict-resolution rules defined in `SPECIES_PACK_SPEC.md` (Modal E).
enum SpeciesMergeStrategy {
  skipExisting('skip_existing'),
  updateEmptyOnly('update_empty_only'),
  overwrite('overwrite');

  const SpeciesMergeStrategy(this.wireValue);
  final String wireValue;
}

enum SpeciesUpsertOutcome {
  inserted,
  updated,
  skipped,
}

/// Thrown when a caller attempts to hard-delete a species profile that still
/// has linked audio detections. Call [SpeciesRepository.archiveSpecies] instead.
class SpeciesInUseException implements Exception {
  const SpeciesInUseException(this.speciesUuid, this.linkedDetectionCount);

  final String speciesUuid;
  final int linkedDetectionCount;

  @override
  String toString() =>
      'SpeciesInUseException: Species "$speciesUuid" is linked to '
      '$linkedDetectionCount detection(s) and cannot be deleted. Archive it instead.';
}

/// Normalizes a binomial scientific name for consistent deduplication
/// (trims whitespace, collapses internal spaces, converts to lowercase).
String normalizeScientificName(String raw) {
  return raw.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
}

/// Repository encapsulating species catalog CRUD, safe retirement,
/// Promote-from-Unknown transactions, and `.frogpack.zip` merge rules.
class SpeciesRepository {
  SpeciesRepository(this._db, {Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final AppDatabase _db;
  final Uuid _uuid;

  Stream<List<SpeciesProfile>> watchSpecies({bool includeArchived = false}) {
    final query = _db.select(_db.speciesProfiles)
      ..orderBy([(t) => OrderingTerm.asc(t.commonName)]);
    if (!includeArchived) {
      query.where((t) => t.isArchived.equals(false));
    }
    return query.watch();
  }

  Future<SpeciesProfile?> getByUuid(String speciesUuid) {
    return (_db.select(_db.speciesProfiles)
          ..where((t) => t.speciesUuid.equals(speciesUuid)))
        .getSingleOrNull();
  }

  /// Creates a new species profile and returns its generated or provided UUID.
  Future<String> createSpecies({
    String? speciesUuid,
    required String commonName,
    String alternateNamesJson = '[]',
    required String scientificName,
    String? taxonomicFamily,
    int? gbifTaxonKey,
    String? amphibiaWebId,
    double? minFreqHz,
    double? maxFreqHz,
    String? callDescription,
    String? habitatAndRegionNotes,
    String? provenanceNotes,
    String license = 'CC-BY-4.0',
    String? referencePhotoRelPath,
    String? referenceAudioRelPath,
  }) async {
    final id = (speciesUuid != null && speciesUuid.trim().isNotEmpty)
        ? speciesUuid.trim()
        : _uuid.v4();
    final trimmedScientific = scientificName.trim();
    final now = DateTime.now().toUtc();

    await _db.into(_db.speciesProfiles).insert(
          SpeciesProfilesCompanion.insert(
            speciesUuid: id,
            commonName: commonName.trim(),
            alternateNamesJson: Value(alternateNamesJson),
            scientificName: trimmedScientific,
            normalizedScientificName:
                normalizeScientificName(trimmedScientific),
            taxonomicFamily: Value(taxonomicFamily?.trim()),
            gbifTaxonKey: Value(gbifTaxonKey),
            amphibiaWebId: Value(amphibiaWebId?.trim()),
            minFreqHz: Value(minFreqHz),
            maxFreqHz: Value(maxFreqHz),
            callDescription: Value(callDescription?.trim()),
            habitatAndRegionNotes: Value(habitatAndRegionNotes?.trim()),
            provenanceNotes: Value(provenanceNotes?.trim()),
            license: Value(license.trim()),
            referencePhotoRelPath: Value(referencePhotoRelPath?.trim()),
            referenceAudioRelPath: Value(referenceAudioRelPath?.trim()),
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        );
    return id;
  }

  /// Matches an incoming Species Pack entry against the local catalog using
  /// the priority order in `SPECIES_PACK_SPEC.md`:
  /// 1. `speciesUuid`
  /// 2. `normalizedScientificName`
  /// 3. `gbifTaxonKey`
  /// 4. `amphibiaWebId`
  Future<SpeciesProfile?> findMatch({
    String? speciesUuid,
    String? scientificName,
    int? gbifTaxonKey,
    String? amphibiaWebId,
  }) async {
    if (speciesUuid != null && speciesUuid.trim().isNotEmpty) {
      final byUuid = await getByUuid(speciesUuid.trim());
      if (byUuid != null) return byUuid;
    }

    if (scientificName != null && scientificName.trim().isNotEmpty) {
      final normalized = normalizeScientificName(scientificName);
      final byName = await (_db.select(_db.speciesProfiles)
            ..where((t) => t.normalizedScientificName.equals(normalized)))
          .getSingleOrNull();
      if (byName != null) return byName;
    }

    if (gbifTaxonKey != null) {
      final byGbif = await (_db.select(_db.speciesProfiles)
            ..where((t) => t.gbifTaxonKey.equals(gbifTaxonKey)))
          .getSingleOrNull();
      if (byGbif != null) return byGbif;
    }

    if (amphibiaWebId != null && amphibiaWebId.trim().isNotEmpty) {
      final byAw = await (_db.select(_db.speciesProfiles)
            ..where((t) => t.amphibiaWebId.equals(amphibiaWebId.trim())))
          .getSingleOrNull();
      if (byAw != null) return byAw;
    }

    return null;
  }

  /// Applies a single Species Pack record using the selected [strategy].
  Future<SpeciesUpsertOutcome> upsertFromPack({
    String? speciesUuid,
    required String commonName,
    String alternateNamesJson = '[]',
    required String scientificName,
    String? taxonomicFamily,
    int? gbifTaxonKey,
    String? amphibiaWebId,
    double? minFreqHz,
    double? maxFreqHz,
    String? callDescription,
    String? habitatAndRegionNotes,
    String? provenanceNotes,
    String license = 'CC-BY-4.0',
    String? referencePhotoRelPath,
    String? referenceAudioRelPath,
    required SpeciesMergeStrategy strategy,
  }) async {
    final existing = await findMatch(
      speciesUuid: speciesUuid,
      scientificName: scientificName,
      gbifTaxonKey: gbifTaxonKey,
      amphibiaWebId: amphibiaWebId,
    );

    if (existing == null) {
      await createSpecies(
        speciesUuid: speciesUuid,
        commonName: commonName,
        alternateNamesJson: alternateNamesJson,
        scientificName: scientificName,
        taxonomicFamily: taxonomicFamily,
        gbifTaxonKey: gbifTaxonKey,
        amphibiaWebId: amphibiaWebId,
        minFreqHz: minFreqHz,
        maxFreqHz: maxFreqHz,
        callDescription: callDescription,
        habitatAndRegionNotes: habitatAndRegionNotes,
        provenanceNotes: provenanceNotes,
        license: license,
        referencePhotoRelPath: referencePhotoRelPath,
        referenceAudioRelPath: referenceAudioRelPath,
      );
      return SpeciesUpsertOutcome.inserted;
    }

    if (strategy == SpeciesMergeStrategy.skipExisting) {
      return SpeciesUpsertOutcome.skipped;
    }

    final now = DateTime.now().toUtc();

    if (strategy == SpeciesMergeStrategy.overwrite) {
      final trimmedScientific = scientificName.trim();
      await (_db.update(_db.speciesProfiles)
            ..where((t) => t.speciesUuid.equals(existing.speciesUuid)))
          .write(
        SpeciesProfilesCompanion(
          commonName: Value(commonName.trim()),
          alternateNamesJson: Value(alternateNamesJson),
          scientificName: Value(trimmedScientific),
          normalizedScientificName: Value(
            normalizeScientificName(trimmedScientific),
          ),
          taxonomicFamily: Value(taxonomicFamily?.trim()),
          gbifTaxonKey: Value(gbifTaxonKey),
          amphibiaWebId: Value(amphibiaWebId?.trim()),
          minFreqHz: Value(minFreqHz),
          maxFreqHz: Value(maxFreqHz),
          callDescription: Value(callDescription?.trim()),
          habitatAndRegionNotes: Value(habitatAndRegionNotes?.trim()),
          provenanceNotes: Value(provenanceNotes?.trim()),
          license: Value(license.trim()),
          referencePhotoRelPath: Value(referencePhotoRelPath?.trim()),
          referenceAudioRelPath: Value(referenceAudioRelPath?.trim()),
          updatedAt: Value(now),
        ),
      );
      return SpeciesUpsertOutcome.updated;
    }

    // SpeciesMergeStrategy.updateEmptyOnly
    final companion = SpeciesProfilesCompanion(
      alternateNamesJson:
          (existing.alternateNamesJson == '[]' && alternateNamesJson != '[]')
              ? Value(alternateNamesJson)
              : const Value.absent(),
      taxonomicFamily: _fillIfEmpty(existing.taxonomicFamily, taxonomicFamily),
      gbifTaxonKey: (existing.gbifTaxonKey == null && gbifTaxonKey != null)
          ? Value(gbifTaxonKey)
          : const Value.absent(),
      amphibiaWebId: _fillIfEmpty(existing.amphibiaWebId, amphibiaWebId),
      minFreqHz: (existing.minFreqHz == null && minFreqHz != null)
          ? Value(minFreqHz)
          : const Value.absent(),
      maxFreqHz: (existing.maxFreqHz == null && maxFreqHz != null)
          ? Value(maxFreqHz)
          : const Value.absent(),
      callDescription: _fillIfEmpty(existing.callDescription, callDescription),
      habitatAndRegionNotes: _fillIfEmpty(
        existing.habitatAndRegionNotes,
        habitatAndRegionNotes,
      ),
      provenanceNotes: _fillIfEmpty(existing.provenanceNotes, provenanceNotes),
      referencePhotoRelPath: _fillIfEmpty(
        existing.referencePhotoRelPath,
        referencePhotoRelPath,
      ),
      referenceAudioRelPath: _fillIfEmpty(
        existing.referenceAudioRelPath,
        referenceAudioRelPath,
      ),
      updatedAt: Value(now),
    );

    await (_db.update(_db.speciesProfiles)
          ..where((t) => t.speciesUuid.equals(existing.speciesUuid)))
        .write(companion);
    return SpeciesUpsertOutcome.updated;
  }

  /// Promote-from-Unknown shortcut (`Analysis Workspace -> Modal D`).
  ///
  /// Atomically creates the new species profile (inheriting the segment's
  /// frequency bounds if not overridden) and confirms the target detection.
  Future<String> promoteDetectionToSpecies({
    required String detectionUuid,
    required String commonName,
    required String scientificName,
    String? taxonomicFamily,
    String? callDescription,
    String? habitatAndRegionNotes,
    String? referencePhotoRelPath,
    String? referenceAudioRelPath,
    double? overrideMinFreqHz,
    double? overrideMaxFreqHz,
  }) {
    return _db.transaction(() async {
      final detection = await (_db.select(_db.detections)
            ..where((t) => t.detectionUuid.equals(detectionUuid)))
          .getSingle();

      final newSpeciesUuid = await createSpecies(
        commonName: commonName,
        scientificName: scientificName,
        taxonomicFamily: taxonomicFamily,
        minFreqHz: overrideMinFreqHz ?? detection.minFreqHz,
        maxFreqHz: overrideMaxFreqHz ?? detection.maxFreqHz,
        callDescription: callDescription,
        habitatAndRegionNotes: habitatAndRegionNotes,
        referencePhotoRelPath: referencePhotoRelPath,
        referenceAudioRelPath: referenceAudioRelPath,
      );

      await (_db.update(_db.detections)
            ..where((t) => t.detectionUuid.equals(detectionUuid)))
          .write(
        DetectionsCompanion(
          speciesUuid: Value(newSpeciesUuid),
          labelStatus: const Value('confirmed'),
          updatedAt: Value(DateTime.now().toUtc()),
        ),
      );

      return newSpeciesUuid;
    });
  }

  /// Deletes a species only if zero detections reference it.
  /// Throws [SpeciesInUseException] otherwise to protect annotation integrity.
  Future<void> deleteSpeciesIfUnused(String speciesUuid) async {
    final countExp = _db.detections.detectionUuid.count();
    final row = await (_db.selectOnly(_db.detections)
          ..addColumns([countExp])
          ..where(_db.detections.speciesUuid.equals(speciesUuid)))
        .getSingle();
    final linkedCount = row.read(countExp) ?? 0;

    if (linkedCount > 0) {
      throw SpeciesInUseException(speciesUuid, linkedCount);
    }

    await (_db.delete(_db.speciesProfiles)
          ..where((t) => t.speciesUuid.equals(speciesUuid)))
        .go();
  }

  Future<void> archiveSpecies(String speciesUuid) async {
    await (_db.update(_db.speciesProfiles)
          ..where((t) => t.speciesUuid.equals(speciesUuid)))
        .write(
      SpeciesProfilesCompanion(
        isArchived: const Value(true),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  Future<void> restoreSpecies(String speciesUuid) async {
    await (_db.update(_db.speciesProfiles)
          ..where((t) => t.speciesUuid.equals(speciesUuid)))
        .write(
      SpeciesProfilesCompanion(
        isArchived: const Value(false),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  Future<List<SpeciesProfile>> getSpeciesList({
    bool includeArchived = false,
  }) {
    final query = _db.select(_db.speciesProfiles)
      ..orderBy([(t) => OrderingTerm.asc(t.commonName)]);
    if (!includeArchived) {
      query.where((t) => t.isArchived.equals(false));
    }
    return query.get();
  }

  Future<void> updateSpecies({
    required String speciesUuid,
    required String commonName,
    String? alternateNamesJson,
    required String scientificName,
    String? taxonomicFamily,
    int? gbifTaxonKey,
    String? amphibiaWebId,
    double? minFreqHz,
    double? maxFreqHz,
    String? callDescription,
    String? habitatAndRegionNotes,
    String? provenanceNotes,
    String? license,
    String? referencePhotoRelPath,
    String? referenceAudioRelPath,
  }) async {
    final trimmedSci = scientificName.trim();
    await (_db.update(_db.speciesProfiles)
          ..where((t) => t.speciesUuid.equals(speciesUuid)))
        .write(
      SpeciesProfilesCompanion(
        commonName: Value(commonName.trim()),
        alternateNamesJson: alternateNamesJson != null
            ? Value(alternateNamesJson)
            : const Value.absent(),
        scientificName: Value(trimmedSci),
        normalizedScientificName: Value(normalizeScientificName(trimmedSci)),
        taxonomicFamily: Value(taxonomicFamily?.trim()),
        gbifTaxonKey: Value(gbifTaxonKey),
        amphibiaWebId: Value(amphibiaWebId?.trim()),
        minFreqHz: Value(minFreqHz),
        maxFreqHz: Value(maxFreqHz),
        callDescription: Value(callDescription?.trim()),
        habitatAndRegionNotes: Value(habitatAndRegionNotes?.trim()),
        provenanceNotes: Value(provenanceNotes?.trim()),
        license: license != null ? Value(license.trim()) : const Value.absent(),
        referencePhotoRelPath: referencePhotoRelPath != null
            ? Value(referencePhotoRelPath.trim())
            : const Value.absent(),
        referenceAudioRelPath: referenceAudioRelPath != null
            ? Value(referenceAudioRelPath.trim())
            : const Value.absent(),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  Future<void> logPackImport({
    required String packName,
    String? packVersion,
    required String sourceFormat,
    String? author,
    String? license,
    required String mergeStrategy,
    required int insertedCount,
    required int updatedCount,
    required int skippedCount,
  }) async {
    await _db.into(_db.speciesPackImports).insert(
          SpeciesPackImportsCompanion.insert(
            packName: packName,
            packVersion: Value(packVersion),
            sourceFormat: sourceFormat,
            author: Value(author),
            license: Value(license),
            mergeStrategy: mergeStrategy,
            insertedCount: Value(insertedCount),
            updatedCount: Value(updatedCount),
            skippedCount: Value(skippedCount),
          ),
        );
  }

  Stream<List<SpeciesPackImport>> watchPackImports() {
    return (_db.select(_db.speciesPackImports)
          ..orderBy([(t) => OrderingTerm.desc(t.importedAt)]))
        .watch();
  }

  Value<String?> _fillIfEmpty(String? existing, String? incoming) {
    final hasExisting = existing != null && existing.trim().isNotEmpty;
    final hasIncoming = incoming != null && incoming.trim().isNotEmpty;
    if (!hasExisting && hasIncoming) {
      return Value(incoming.trim());
    }
    return const Value.absent();
  }
}
