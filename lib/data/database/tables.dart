import 'package:drift/drift.dart';

/// Catalog of frog and toad species profiles.
///
/// Matches the schema and deduplication keys defined in `SPECIES_PACK_SPEC.md`:
/// - Primary key: [speciesUuid] (UUIDv4)
/// - Secondary deduplication keys: [normalizedScientificName],
///   [gbifTaxonKey], and [amphibiaWebId]
/// - Managed media references are stored strictly as relative paths inside
///   `%LOCALAPPDATA%\FroggyCalls\media\`.
class SpeciesProfiles extends Table {
  TextColumn get speciesUuid => text()();

  TextColumn get commonName => text()();

  /// JSON-encoded array of alternate common names (e.g. `["Eastern Gray Treefrog"]`).
  TextColumn get alternateNamesJson =>
      text().withDefault(const Constant('[]'))();

  TextColumn get scientificName => text()();

  /// Lowercase, whitespace-normalized binomial used for case-insensitive
  /// taxonomic deduplication during `.frogpack.zip` and CSV imports.
  TextColumn get normalizedScientificName => text().unique()();

  TextColumn get taxonomicFamily => text().nullable()();

  IntColumn get gbifTaxonKey => integer().nullable()();

  TextColumn get amphibiaWebId => text().nullable()();

  RealColumn get minFreqHz => real().nullable()();

  RealColumn get maxFreqHz => real().nullable()();

  TextColumn get callDescription => text().nullable()();

  TextColumn get habitatAndRegionNotes => text().nullable()();

  TextColumn get provenanceNotes => text().nullable()();

  /// Data/media attribution license (default `CC-BY-4.0` per dual-licensing rules).
  TextColumn get license => text().withDefault(const Constant('CC-BY-4.0'))();

  /// Relative path inside `%LOCALAPPDATA%\FroggyCalls\media\`.
  TextColumn get referencePhotoRelPath => text().nullable()();

  /// Relative path inside `%LOCALAPPDATA%\FroggyCalls\media\`.
  TextColumn get referenceAudioRelPath => text().nullable()();

  /// Safe retirement flag. Profiles referenced by detections cannot be
  /// hard-deleted and must be archived instead.
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();

  TextColumn get syncStatus =>
      text().withDefault(const Constant('local_only'))();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {speciesUuid};
}

/// Imported local field audio recordings (v1.0 max 512 MB per file).
class AudioRecordings extends Table {
  TextColumn get recordingUuid => text()();

  TextColumn get title => text()();

  /// Path to the audio file on the local workstation.
  TextColumn get sourceFilePath => text()();

  TextColumn get fileName => text()();

  /// Lowercase format identifier: `wav`, `flac`, `mp3`, or `ogg`.
  TextColumn get fileFormat => text()();

  IntColumn get fileSizeBytes => integer()();

  IntColumn get sampleRateHz => integer().nullable()();

  IntColumn get channels => integer().nullable()();

  IntColumn get durationMs => integer().nullable()();

  DateTimeColumn get recordedAt => dateTime().nullable()();

  TextColumn get siteName => text().nullable()();

  RealColumn get latitude => real().nullable()();

  RealColumn get longitude => real().nullable()();

  /// Defaults to `true` to protect sensitive amphibian habitats from accidental
  /// coordinate exposure during exports or bug submissions.
  BoolColumn get isLocationSensitive =>
      boolean().withDefault(const Constant(true))();

  TextColumn get notes => text().nullable()();

  /// One of: `unreviewed`, `in_progress`, `reviewed`, `mock_analyzed`.
  TextColumn get analysisStatus =>
      text().withDefault(const Constant('unreviewed'))();

  TextColumn get syncStatus =>
      text().withDefault(const Constant('local_only'))();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {recordingUuid};
}

/// Time-frequency call annotations and automated/mock detections linked to an
/// [AudioRecordings] entry and optionally a [SpeciesProfiles] entry.
class Detections extends Table {
  TextColumn get detectionUuid => text()();

  TextColumn get recordingUuid => text().references(
        AudioRecordings,
        #recordingUuid,
        onDelete: KeyAction.cascade,
      )();

  /// Nullable for `UNKNOWN_FROG` segments prior to identification or promotion.
  /// `KeyAction.restrict` enforces the safe-retirement rule at the SQLite layer.
  TextColumn get speciesUuid => text().nullable().references(
        SpeciesProfiles,
        #speciesUuid,
        onDelete: KeyAction.restrict,
      )();

  /// One of: `unknown_frog`, `suggested`, `confirmed`, `rejected`.
  TextColumn get labelStatus =>
      text().withDefault(const Constant('unknown_frog'))();

  IntColumn get startMs => integer()();

  IntColumn get endMs => integer()();

  RealColumn get minFreqHz => real().nullable()();

  RealColumn get maxFreqHz => real().nullable()();

  /// Model confidence in `[0.0, 1.0]`, or null for manual biologist labels.
  RealColumn get confidence => real().nullable()();

  /// Engine or workflow tag (e.g. `manual`, `mock_v0_1`, `ml_v2_0`).
  TextColumn get sourceEngine => text().withDefault(const Constant('manual'))();

  TextColumn get reviewerNotes => text().nullable()();

  TextColumn get syncStatus =>
      text().withDefault(const Constant('local_only'))();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {detectionUuid};
}

/// Audit log of `.frogpack.zip` and `species_template.csv` imports.
class SpeciesPackImports extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get packName => text()();

  TextColumn get packVersion => text().nullable()();

  TextColumn get sourceFormat => text()(); // `frogpack_zip` or `csv`

  TextColumn get author => text().nullable()();

  TextColumn get license => text().nullable()();

  /// `skip_existing`, `update_empty_only`, or `overwrite`.
  TextColumn get mergeStrategy => text()();

  IntColumn get insertedCount => integer().withDefault(const Constant(0))();

  IntColumn get updatedCount => integer().withDefault(const Constant(0))();

  IntColumn get skippedCount => integer().withDefault(const Constant(0))();

  DateTimeColumn get importedAt => dateTime().withDefault(currentDateAndTime)();
}

/// Lightweight local key-value settings store.
class AppSettings extends Table {
  TextColumn get key => text()();

  TextColumn get value => text()();

  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

/// Per-species curated audio sample library (`v1.1` / schema v2).
///
/// Stores multiple manual/clipped audio snippets assigned to a frog species,
/// with [isFeatured] marking the primary playable snippet on the species card.
class SpeciesAudioSamples extends Table {
  TextColumn get sampleUuid => text()();

  TextColumn get speciesUuid => text().references(
        SpeciesProfiles,
        #speciesUuid,
        onDelete: KeyAction.cascade,
      )();

  TextColumn get sourceRecordingUuid => text().nullable()();

  TextColumn get sourceDetectionUuid => text().nullable()();

  /// Relative path inside `%LOCALAPPDATA%\FroggyCalls\media\`.
  TextColumn get audioRelPath => text()();

  TextColumn get label => text()();

  IntColumn get startMs => integer().nullable()();

  IntColumn get endMs => integer().nullable()();

  IntColumn get durationMs => integer().nullable()();

  RealColumn get minFreqHz => real().nullable()();

  RealColumn get maxFreqHz => real().nullable()();

  /// Marks the featured playable snippet for this frog species.
  BoolColumn get isFeatured => boolean().withDefault(const Constant(false))();

  TextColumn get notes => text().nullable()();

  TextColumn get syncStatus =>
      text().withDefault(const Constant('local_only'))();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {sampleUuid};
}
