import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../database/app_database.dart';

/// v1.0 per-file audio size ceiling: 512 MB (536,870,912 bytes).
/// Larger recordings should be split using the Audacity guide in
/// `docs/user_guide/01_AUDIO_PREP.md`.
const int kMaxAudioFileSizeBytes = 512 * 1024 * 1024;

/// Audio container extensions supported by Froggy Calls v1.0.
const Set<String> kSupportedAudioFormats = {'wav', 'flac', 'mp3', 'ogg'};

class AudioFileTooLargeException implements Exception {
  const AudioFileTooLargeException({
    required this.fileName,
    required this.fileSizeBytes,
    this.maxBytes = kMaxAudioFileSizeBytes,
  });

  final String fileName;
  final int fileSizeBytes;
  final int maxBytes;

  @override
  String toString() {
    final mb = (fileSizeBytes / (1024 * 1024)).toStringAsFixed(1);
    final limitMb = (maxBytes / (1024 * 1024)).toStringAsFixed(0);
    return 'AudioFileTooLargeException: "$fileName" ($mb MB) exceeds the '
        'v1.0 limit of $limitMb MB. Split the file using the Audacity guide '
        '(docs/user_guide/01_AUDIO_PREP.md).';
  }
}

class UnsupportedAudioFormatException implements Exception {
  const UnsupportedAudioFormatException(this.fileFormat);

  final String fileFormat;

  @override
  String toString() =>
      'UnsupportedAudioFormatException: ".$fileFormat" is not supported in '
      'Froggy Calls v1.0. Supported formats: ${kSupportedAudioFormats.join(', ')}.';
}

/// Repository for audio library entries and time-frequency call detections.
class RecordingRepository {
  RecordingRepository(this._db, {Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final AppDatabase _db;
  final Uuid _uuid;

  Stream<List<AudioRecording>> watchLibrary() {
    return (_db.select(_db.audioRecordings)
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  Future<AudioRecording?> getRecording(String recordingUuid) {
    return (_db.select(_db.audioRecordings)
          ..where((t) => t.recordingUuid.equals(recordingUuid)))
        .getSingleOrNull();
  }

  Stream<AudioRecording?> watchRecording(String recordingUuid) {
    return (_db.select(_db.audioRecordings)
          ..where((t) => t.recordingUuid.equals(recordingUuid)))
        .watchSingleOrNull();
  }

  /// Registers a local audio file after enforcing v1.0 format and 512 MB gates.
  Future<String> addRecording({
    String? recordingUuid,
    required String title,
    required String sourceFilePath,
    required String fileName,
    required String fileFormat,
    required int fileSizeBytes,
    int? sampleRateHz,
    int? channels,
    int? durationMs,
    DateTime? recordedAt,
    String? siteName,
    double? latitude,
    double? longitude,
    bool isLocationSensitive = true,
    String? notes,
  }) async {
    final normalizedFormat =
        fileFormat.trim().toLowerCase().replaceFirst('.', '');
    if (!kSupportedAudioFormats.contains(normalizedFormat)) {
      throw UnsupportedAudioFormatException(normalizedFormat);
    }
    if (fileSizeBytes > kMaxAudioFileSizeBytes) {
      throw AudioFileTooLargeException(
        fileName: fileName,
        fileSizeBytes: fileSizeBytes,
      );
    }

    final id = (recordingUuid != null && recordingUuid.trim().isNotEmpty)
        ? recordingUuid.trim()
        : _uuid.v4();
    final now = DateTime.now().toUtc();

    await _db.into(_db.audioRecordings).insert(
          AudioRecordingsCompanion.insert(
            recordingUuid: id,
            title: title.trim(),
            sourceFilePath: sourceFilePath.trim(),
            fileName: fileName.trim(),
            fileFormat: normalizedFormat,
            fileSizeBytes: fileSizeBytes,
            sampleRateHz: Value(sampleRateHz),
            channels: Value(channels),
            durationMs: Value(durationMs),
            recordedAt: Value(recordedAt),
            siteName: Value(siteName?.trim()),
            latitude: Value(latitude),
            longitude: Value(longitude),
            isLocationSensitive: Value(isLocationSensitive),
            notes: Value(notes?.trim()),
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        );
    return id;
  }

  Future<void> deleteRecording(String recordingUuid) async {
    await (_db.delete(_db.audioRecordings)
          ..where((t) => t.recordingUuid.equals(recordingUuid)))
        .go();
  }

  Future<void> updateRecordingMetadata({
    required String recordingUuid,
    String? title,
    DateTime? recordedAt,
    String? siteName,
    double? latitude,
    double? longitude,
    bool? isLocationSensitive,
    String? notes,
  }) async {
    await (_db.update(_db.audioRecordings)
          ..where((t) => t.recordingUuid.equals(recordingUuid)))
        .write(
      AudioRecordingsCompanion(
        title: title != null ? Value(title.trim()) : const Value.absent(),
        recordedAt:
            recordedAt != null ? Value(recordedAt) : const Value.absent(),
        siteName:
            siteName != null ? Value(siteName.trim()) : const Value.absent(),
        latitude: latitude != null ? Value(latitude) : const Value.absent(),
        longitude: longitude != null ? Value(longitude) : const Value.absent(),
        isLocationSensitive: isLocationSensitive != null
            ? Value(isLocationSensitive)
            : const Value.absent(),
        notes: notes != null ? Value(notes.trim()) : const Value.absent(),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  Future<void> updateAnalysisStatus(
    String recordingUuid,
    String analysisStatus,
  ) async {
    await (_db.update(_db.audioRecordings)
          ..where((t) => t.recordingUuid.equals(recordingUuid)))
        .write(
      AudioRecordingsCompanion(
        analysisStatus: Value(analysisStatus),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  Stream<List<Detection>> watchDetectionsForRecording(String recordingUuid) {
    return (_db.select(_db.detections)
          ..where((t) => t.recordingUuid.equals(recordingUuid))
          ..orderBy([(t) => OrderingTerm.asc(t.startMs)]))
        .watch();
  }

  Future<String> addDetection({
    String? detectionUuid,
    required String recordingUuid,
    String? speciesUuid,
    String labelStatus = 'unknown_frog',
    required int startMs,
    required int endMs,
    double? minFreqHz,
    double? maxFreqHz,
    double? confidence,
    String sourceEngine = 'manual',
    String? reviewerNotes,
  }) async {
    if (endMs < startMs) {
      throw ArgumentError('endMs ($endMs) must be >= startMs ($startMs).');
    }

    final id = (detectionUuid != null && detectionUuid.trim().isNotEmpty)
        ? detectionUuid.trim()
        : _uuid.v4();
    final now = DateTime.now().toUtc();

    await _db.into(_db.detections).insert(
          DetectionsCompanion.insert(
            detectionUuid: id,
            recordingUuid: recordingUuid,
            speciesUuid: Value(speciesUuid),
            labelStatus: Value(labelStatus),
            startMs: startMs,
            endMs: endMs,
            minFreqHz: Value(minFreqHz),
            maxFreqHz: Value(maxFreqHz),
            confidence: Value(confidence),
            sourceEngine: Value(sourceEngine),
            reviewerNotes: Value(reviewerNotes?.trim()),
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        );
    return id;
  }

  Future<List<Detection>> getDetectionsForRecording(String recordingUuid) {
    return (_db.select(_db.detections)
          ..where((t) => t.recordingUuid.equals(recordingUuid))
          ..orderBy([(t) => OrderingTerm.asc(t.startMs)]))
        .get();
  }

  Future<Detection?> getDetection(String detectionUuid) {
    return (_db.select(_db.detections)
          ..where((t) => t.detectionUuid.equals(detectionUuid)))
        .getSingleOrNull();
  }

  Future<List<Detection>> getAllDetections() {
    return (_db.select(_db.detections)
          ..orderBy([(t) => OrderingTerm.asc(t.startMs)]))
        .get();
  }

  Future<void> updateDetectionLabel({
    required String detectionUuid,
    required String labelStatus,
    String? speciesUuid,
    bool clearSpeciesUuid = false,
    String? reviewerNotes,
  }) async {
    await (_db.update(_db.detections)
          ..where((t) => t.detectionUuid.equals(detectionUuid)))
        .write(
      DetectionsCompanion(
        labelStatus: Value(labelStatus),
        speciesUuid: clearSpeciesUuid
            ? const Value(null)
            : (speciesUuid != null ? Value(speciesUuid) : const Value.absent()),
        reviewerNotes: reviewerNotes != null
            ? Value(reviewerNotes.trim())
            : const Value.absent(),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  Future<void> clearAutoDetectionsForRecording(String recordingUuid) async {
    await (_db.delete(_db.detections)
          ..where(
            (t) =>
                t.recordingUuid.equals(recordingUuid) &
                t.sourceEngine.equals('manual').not(),
          ))
        .go();
  }

  Future<void> deleteDetection(String detectionUuid) async {
    await (_db.delete(_db.detections)
          ..where((t) => t.detectionUuid.equals(detectionUuid)))
        .go();
  }
}
