import '../../core/logging/app_logger.dart';
import '../database/app_database.dart';
import '../repositories/recording_repository.dart';
import '../repositories/species_repository.dart';
import 'analysis_port.dart';

class AnalysisRunSummary {
  const AnalysisRunSummary({
    required this.recordingUuid,
    required this.totalDetections,
    required this.knownMatchedCount,
    required this.uncatalogedKnownSpeciesNames,
    required this.unknownCount,
    required this.engineName,
  });

  final String recordingUuid;
  final int totalDetections;
  final int knownMatchedCount;
  final List<String> uncatalogedKnownSpeciesNames;
  final int unknownCount;
  final String engineName;
}

/// Runs [AudioAnalysisPort] on a stored [AudioRecording] and resolves returned
/// segments against the local [SpeciesRepository] catalog (`API_CONTRACT.md`
/// Section 3.3).
class AnalysisOrchestrator {
  AnalysisOrchestrator({
    required RecordingRepository recordingRepo,
    required SpeciesRepository speciesRepo,
    required AppLogger logger,
  })  : _recordingRepo = recordingRepo,
        _speciesRepo = speciesRepo,
        _logger = logger;

  final RecordingRepository _recordingRepo;
  final SpeciesRepository _speciesRepo;
  final AppLogger _logger;

  Future<AnalysisRunSummary> runAnalysis({
    required AudioRecording recording,
    required AudioAnalysisPort port,
    double minConfidence = 0.50,
    bool replacePreviousAutoDetections = true,
  }) async {
    final request = AnalysisRequest(
      audioFileId: recording.recordingUuid,
      audioPath: recording.sourceFilePath,
      options: AnalysisOptions(
        minConfidence: minConfidence,
        latitude: recording.isLocationSensitive ? null : recording.latitude,
        longitude: recording.isLocationSensitive ? null : recording.longitude,
        recordingDate: recording.recordedAt?.toUtc().toIso8601String(),
      ),
      metadata: {
        if (recording.sampleRateHz != null)
          'sample_rate_hz': recording.sampleRateHz,
        if (recording.channels != null) 'channels': recording.channels,
        if (recording.durationMs != null)
          'duration_sec': recording.durationMs! / 1000.0,
      },
    );

    _logger.info(
      'Starting analysis of "${recording.fileName}" with ${port.engineName}',
      scope: 'AnalysisOrchestrator',
    );

    try {
      final response = await port.analyzeAudio(request);

      if (replacePreviousAutoDetections) {
        await _recordingRepo.clearAutoDetectionsForRecording(
          recording.recordingUuid,
        );
      }

      var knownMatched = 0;
      var unknownCount = 0;
      final uncatalogedNames = <String>{};

      for (final seg in response.detections) {
        String? matchedSpeciesUuid;
        var labelStatus = 'unknown_frog';
        String? notes = seg.metadata['note']?.toString();

        if (seg.classificationType == DetectionClassification.known) {
          final gbifInt =
              seg.gbifTaxonKey != null ? int.tryParse(seg.gbifTaxonKey!) : null;
          final species = await _speciesRepo.findMatch(
            gbifTaxonKey: gbifInt,
            scientificName: seg.scientificName,
          );
          if (species != null) {
            matchedSpeciesUuid = species.speciesUuid;
            labelStatus = 'suggested';
            knownMatched++;
          } else {
            // Section 3.3 Rule 3: Species not yet in local catalog.
            labelStatus = 'suggested';
            final sci = seg.scientificName ?? 'Unregistered Species';
            uncatalogedNames.add(sci);
            notes = [
              'Suggested scientific_name: $sci (not yet in local catalog)',
              if (notes != null && notes.isNotEmpty) notes,
            ].join(' — ');
          }
        } else {
          unknownCount++;
        }

        await _recordingRepo.addDetection(
          detectionUuid: seg.segmentId,
          recordingUuid: recording.recordingUuid,
          speciesUuid: matchedSpeciesUuid,
          labelStatus: labelStatus,
          startMs: (seg.startSec * 1000).round(),
          endMs: (seg.endSec * 1000).round(),
          minFreqHz: seg.lowFreqHz?.toDouble(),
          maxFreqHz: seg.highFreqHz?.toDouble(),
          confidence: seg.confidence,
          sourceEngine: '${response.engineName}@${response.engineVersion}',
          reviewerNotes: notes,
        );
      }

      final nextStatus =
          port.engineName.contains('mock') ? 'mock_analyzed' : 'in_progress';
      await _recordingRepo.updateAnalysisStatus(
        recording.recordingUuid,
        nextStatus,
      );

      _logger.info(
        'Completed analysis of "${recording.fileName}": '
        '${response.detections.length} detections ($knownMatched matched, '
        '$unknownCount unknown).',
        scope: 'AnalysisOrchestrator',
      );

      return AnalysisRunSummary(
        recordingUuid: recording.recordingUuid,
        totalDetections: response.detections.length,
        knownMatchedCount: knownMatched,
        uncatalogedKnownSpeciesNames: uncatalogedNames.toList(),
        unknownCount: unknownCount,
        engineName: response.engineName,
      );
    } on AnalysisPortException catch (e, st) {
      _logger.error(
        'Analysis failed for "${recording.fileName}" (${e.code.wireCode})',
        scope: 'AnalysisOrchestrator',
        error: e,
        stackTrace: st,
      );
      rethrow;
    }
  }
}
