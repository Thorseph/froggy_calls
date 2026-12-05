import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:csv/csv.dart';

import '../database/app_database.dart';

enum ExportFormat { csv, json }

class DetectionExportRow {
  const DetectionExportRow({
    required this.detection,
    required this.recording,
    this.species,
  });

  final Detection detection;
  final AudioRecording recording;
  final SpeciesProfile? species;
}

/// Exports verified or all detections alongside recording metadata to UTF-8
/// CSV (Excel / R / Python / GIS) or JSON off the main UI thread (`FR-11`).
class DataExportService {
  const DataExportService();

  Future<File> exportDetections({
    required File destinationFile,
    required List<DetectionExportRow> rows,
    required ExportFormat format,
    bool redactSensitiveCoordinates = true,
  }) async {
    final payload = rows
        .map(
          (r) => _ExportSerializableRow(
            detectionUuid: r.detection.detectionUuid,
            recordingUuid: r.recording.recordingUuid,
            recordingTitle: r.recording.title,
            fileName: r.recording.fileName,
            siteName: r.recording.siteName ?? '',
            recordedAtIso:
                r.recording.recordedAt?.toUtc().toIso8601String() ?? '',
            latitude:
                (redactSensitiveCoordinates && r.recording.isLocationSensitive)
                    ? null
                    : r.recording.latitude,
            longitude:
                (redactSensitiveCoordinates && r.recording.isLocationSensitive)
                    ? null
                    : r.recording.longitude,
            locationRedacted:
                redactSensitiveCoordinates && r.recording.isLocationSensitive,
            startSec: r.detection.startMs / 1000.0,
            endSec: r.detection.endMs / 1000.0,
            labelStatus: r.detection.labelStatus,
            scientificName: r.species?.scientificName ?? 'UNKNOWN_FROG',
            commonName: r.species?.commonName ?? 'Unknown Frog',
            gbifTaxonKey: r.species?.gbifTaxonKey?.toString() ?? '',
            minFreqHz: r.detection.minFreqHz,
            maxFreqHz: r.detection.maxFreqHz,
            confidence: r.detection.confidence,
            sourceEngine: r.detection.sourceEngine,
            reviewerNotes: r.detection.reviewerNotes ?? '',
          ),
        )
        .toList();

    final encoded = await Isolate.run(() {
      if (format == ExportFormat.csv) {
        final csvRows = <List<dynamic>>[
          [
            'detection_uuid',
            'recording_uuid',
            'recording_title',
            'file_name',
            'site_name',
            'recorded_at_utc',
            'latitude',
            'longitude',
            'location_redacted',
            'start_sec',
            'end_sec',
            'label_status',
            'scientific_name',
            'common_name',
            'gbif_taxon_key',
            'min_freq_hz',
            'max_freq_hz',
            'confidence',
            'source_engine',
            'reviewer_notes',
          ],
          for (final r in payload)
            [
              r.detectionUuid,
              r.recordingUuid,
              r.recordingTitle,
              r.fileName,
              r.siteName,
              r.recordedAtIso,
              r.latitude?.toStringAsFixed(6) ?? '',
              r.longitude?.toStringAsFixed(6) ?? '',
              r.locationRedacted.toString(),
              r.startSec.toStringAsFixed(3),
              r.endSec.toStringAsFixed(3),
              r.labelStatus,
              r.scientificName,
              r.commonName,
              r.gbifTaxonKey,
              r.minFreqHz?.toStringAsFixed(1) ?? '',
              r.maxFreqHz?.toStringAsFixed(1) ?? '',
              r.confidence?.toStringAsFixed(3) ?? '',
              r.sourceEngine,
              r.reviewerNotes,
            ],
        ];
        return Csv(autoDetect: false).encode(csvRows);
      }

      return const JsonEncoder.withIndent('  ').convert({
        'export_version': '1.0',
        'exported_at_utc': DateTime.now().toUtc().toIso8601String(),
        'record_count': payload.length,
        'detections': [
          for (final r in payload)
            {
              'detection_uuid': r.detectionUuid,
              'recording_uuid': r.recordingUuid,
              'recording_title': r.recordingTitle,
              'file_name': r.fileName,
              'site_name': r.siteName.isEmpty ? null : r.siteName,
              'recorded_at_utc':
                  r.recordedAtIso.isEmpty ? null : r.recordedAtIso,
              'latitude': r.latitude,
              'longitude': r.longitude,
              'location_redacted': r.locationRedacted,
              'start_sec': r.startSec,
              'end_sec': r.endSec,
              'label_status': r.labelStatus,
              'scientific_name': r.scientificName,
              'common_name': r.commonName,
              'gbif_taxon_key': r.gbifTaxonKey.isEmpty ? null : r.gbifTaxonKey,
              'min_freq_hz': r.minFreqHz,
              'max_freq_hz': r.maxFreqHz,
              'confidence': r.confidence,
              'source_engine': r.sourceEngine,
              'reviewer_notes':
                  r.reviewerNotes.isEmpty ? null : r.reviewerNotes,
            },
        ],
      });
    });

    await destinationFile.parent.create(recursive: true);
    return destinationFile.writeAsString(encoded, flush: true);
  }
}

class _ExportSerializableRow {
  const _ExportSerializableRow({
    required this.detectionUuid,
    required this.recordingUuid,
    required this.recordingTitle,
    required this.fileName,
    required this.siteName,
    required this.recordedAtIso,
    required this.latitude,
    required this.longitude,
    required this.locationRedacted,
    required this.startSec,
    required this.endSec,
    required this.labelStatus,
    required this.scientificName,
    required this.commonName,
    required this.gbifTaxonKey,
    required this.minFreqHz,
    required this.maxFreqHz,
    required this.confidence,
    required this.sourceEngine,
    required this.reviewerNotes,
  });

  final String detectionUuid;
  final String recordingUuid;
  final String recordingTitle;
  final String fileName;
  final String siteName;
  final String recordedAtIso;
  final double? latitude;
  final double? longitude;
  final bool locationRedacted;
  final double startSec;
  final double endSec;
  final String labelStatus;
  final String scientificName;
  final String commonName;
  final String gbifTaxonKey;
  final double? minFreqHz;
  final double? maxFreqHz;
  final double? confidence;
  final String sourceEngine;
  final String reviewerNotes;
}
