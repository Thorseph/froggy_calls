import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../repositories/recording_repository.dart';
import 'analysis_port.dart';

/// Built-in deterministic offline mock engine implementing `API_CONTRACT.md`
/// Section 5.
class MockAudioAnalysisAdapter implements AudioAnalysisPort {
  MockAudioAnalysisAdapter({
    this.simulatedDelay = const Duration(milliseconds: 250),
    this.requireFileOnDisk = true,
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  final Duration simulatedDelay;
  final bool requireFileOnDisk;
  final Uuid _uuid;

  @override
  String get engineName => 'mock-frog-matcher';

  @override
  String get engineVersion => '0.1.0';

  @override
  Future<EngineHealthStatus> checkHealth() async {
    return EngineHealthStatus(
      isHealthy: true,
      contractVersion: '1.0',
      engineName: engineName,
      engineVersion: engineVersion,
      supportedFormats: kSupportedAudioFormats.toList(),
      maxFileSizeMb: 512,
      message: 'Built-in offline Mock Frog Matcher is ready.',
    );
  }

  @override
  Future<AnalysisResponse> analyzeAudio(AnalysisRequest request) async {
    if (simulatedDelay > Duration.zero) {
      await Future<void>.delayed(simulatedDelay);
    }

    final audioFile = File(request.audioPath);
    if (requireFileOnDisk && !await audioFile.exists()) {
      throw AnalysisPortException(
        code: AnalysisPortErrorCode.fileNotFound,
        message: 'Audio file "${request.audioPath}" was not found on disk.',
      );
    }

    if (await audioFile.exists()) {
      final bytes = await audioFile.length();
      if (bytes > kMaxAudioFileSizeBytes) {
        throw AnalysisPortException(
          code: AnalysisPortErrorCode.fileTooLarge,
          message: 'Audio file exceeds the 512 MB limit for v1.0 analysis.',
          details: {
            'file_size_bytes': bytes,
            'max_bytes': kMaxAudioFileSizeBytes
          },
        );
      }
    }

    final fileName = p.basename(request.audioPath).toLowerCase();
    final ext = p.extension(fileName).replaceFirst('.', '');
    if (!kSupportedAudioFormats.contains(ext) ||
        fileName.contains('corrupted') ||
        fileName.contains('malformed')) {
      throw AnalysisPortException(
        code: AnalysisPortErrorCode.unsupportedFormat,
        message: 'Unsupported or corrupted audio file "$fileName".',
      );
    }

    // Sidecar override: `<audio_path>.mock.json` or `<stem>.mock.json`
    final sidecarCandidates = [
      File('${request.audioPath}.mock.json'),
      File(
        p.join(
          p.dirname(request.audioPath),
          '${p.basenameWithoutExtension(request.audioPath)}.mock.json',
        ),
      ),
    ];
    for (final sidecar in sidecarCandidates) {
      if (await sidecar.exists()) {
        try {
          final decoded =
              jsonDecode(await sidecar.readAsString()) as Map<String, dynamic>;
          return AnalysisResponse.fromJson(decoded);
        } catch (e) {
          throw AnalysisPortException(
            code: AnalysisPortErrorCode.malformedResponse,
            message: 'Invalid mock sidecar JSON in "${sidecar.path}": $e',
          );
        }
      }
    }

    // Zero-detection silence fixture support.
    if (fileName.contains('silence')) {
      return AnalysisResponse(
        contractVersion: '1.0',
        engineName: engineName,
        engineVersion: engineVersion,
        audioFileId: request.audioFileId,
        detections: const [],
        metadata: const {'mode': 'mock_silence'},
      );
    }

    final durationSec =
        ((request.metadata['duration_sec'] as num?)?.toDouble() ?? 30.0)
            .clamp(6.0, 7200.0);

    final templates = <_MockTemplate>[
      const _MockTemplate(
        fractionStart: 0.10,
        fractionEnd: 0.20,
        classification: DetectionClassification.known,
        scientificName: 'Dryophytes versicolor',
        gbifTaxonKey: '2427545',
        confidence: 0.93,
        lowFreqHz: 1800,
        highFreqHz: 2600,
        note: 'Harmonic trill matching Gray Treefrog band',
      ),
      const _MockTemplate(
        fractionStart: 0.34,
        fractionEnd: 0.44,
        classification: DetectionClassification.unknownFrog,
        scientificName: null,
        gbifTaxonKey: null,
        confidence: 0.78,
        lowFreqHz: 950,
        highFreqHz: 1450,
        note: 'Distinct pulse train outside default reference set',
      ),
      const _MockTemplate(
        fractionStart: 0.56,
        fractionEnd: 0.68,
        classification: DetectionClassification.known,
        scientificName: 'Lithobates catesbeianus',
        gbifTaxonKey: '2427091',
        confidence: 0.87,
        lowFreqHz: 220,
        highFreqHz: 1250,
        note: 'Low-frequency bellow matching American Bullfrog',
      ),
      const _MockTemplate(
        fractionStart: 0.78,
        fractionEnd: 0.88,
        classification: DetectionClassification.known,
        scientificName: 'Pseudacris crucifer',
        gbifTaxonKey: '2427646',
        confidence: 0.84,
        lowFreqHz: 2550,
        highFreqHz: 3450,
        note: 'High ascending peep matching Spring Peeper',
      ),
    ];

    final minConfidence = request.options.minConfidence;
    final detections = <DetectionSegmentDto>[];
    for (final t in templates) {
      if (t.confidence < minConfidence) continue;
      final startSec = double.parse(
        (durationSec * t.fractionStart).toStringAsFixed(2),
      );
      final rawEnd = durationSec * t.fractionEnd;
      final endSec = double.parse(
        (rawEnd > startSec + 0.5 ? rawEnd : startSec + 0.5).toStringAsFixed(2),
      );
      detections.add(
        DetectionSegmentDto(
          segmentId: _uuid.v5(
            Namespace.url.value,
            '${request.audioFileId}:${t.fractionStart}',
          ),
          startSec: startSec,
          endSec: endSec,
          classificationType: t.classification,
          scientificName: t.scientificName,
          gbifTaxonKey: t.gbifTaxonKey,
          confidence: t.confidence,
          lowFreqHz: t.lowFreqHz,
          highFreqHz: t.highFreqHz,
          metadata: {'note': t.note, 'simulated': true},
        ),
      );
    }

    return AnalysisResponse(
      contractVersion: '1.0',
      engineName: engineName,
      engineVersion: engineVersion,
      audioFileId: request.audioFileId,
      detections: detections,
      metadata: const {'processing_time_ms': 15, 'mode': 'mock_deterministic'},
    );
  }
}

class _MockTemplate {
  const _MockTemplate({
    required this.fractionStart,
    required this.fractionEnd,
    required this.classification,
    required this.scientificName,
    required this.gbifTaxonKey,
    required this.confidence,
    required this.lowFreqHz,
    required this.highFreqHz,
    required this.note,
  });

  final double fractionStart;
  final double fractionEnd;
  final DetectionClassification classification;
  final String? scientificName;
  final String? gbifTaxonKey;
  final double confidence;
  final int lowFreqHz;
  final int highFreqHz;
  final String note;
}
