/// Standardized error codes from `docs/developer/API_CONTRACT.md` Section 4.
enum AnalysisPortErrorCode {
  invalidRequest(400, 'INVALID_REQUEST'),
  fileNotFound(404, 'FILE_NOT_FOUND'),
  fileTooLarge(413, 'FILE_TOO_LARGE'),
  unsupportedFormat(415, 'UNSUPPORTED_FORMAT'),
  contractVersionMismatch(426, 'CONTRACT_VERSION_MISMATCH'),
  internalEngineError(500, 'INTERNAL_ENGINE_ERROR'),
  engineTimeout(504, 'ENGINE_TIMEOUT'),
  engineUnreachable(null, 'ENGINE_UNREACHABLE'),
  malformedResponse(null, 'MALFORMED_RESPONSE');

  const AnalysisPortErrorCode(this.httpStatus, this.wireCode);

  final int? httpStatus;
  final String wireCode;

  static AnalysisPortErrorCode fromHttpStatusAndWireCode({
    int? statusCode,
    String? wireCode,
  }) {
    for (final value in values) {
      if (wireCode != null && value.wireCode == wireCode) {
        return value;
      }
    }
    for (final value in values) {
      if (statusCode != null && value.httpStatus == statusCode) {
        return value;
      }
    }
    return internalEngineError;
  }
}

class AnalysisPortException implements Exception {
  const AnalysisPortException({
    required this.code,
    required this.message,
    this.details = const {},
  });

  final AnalysisPortErrorCode code;
  final String message;
  final Map<String, dynamic> details;

  @override
  String toString() => 'AnalysisPortException(${code.wireCode}): $message';
}

enum DetectionClassification {
  known('KNOWN'),
  unknownFrog('UNKNOWN_FROG');

  const DetectionClassification(this.wireValue);
  final String wireValue;

  static DetectionClassification fromWire(String raw) {
    return switch (raw.trim().toUpperCase()) {
      'KNOWN' => DetectionClassification.known,
      'UNKNOWN_FROG' => DetectionClassification.unknownFrog,
      _ => throw FormatException('Unknown classification_type "$raw".'),
    };
  }
}

class EngineHealthStatus {
  const EngineHealthStatus({
    required this.isHealthy,
    required this.contractVersion,
    required this.engineName,
    required this.engineVersion,
    this.supportedFormats = const ['wav', 'mp3', 'flac', 'ogg'],
    this.maxFileSizeMb = 512,
    this.message,
  });

  final bool isHealthy;
  final String contractVersion;
  final String engineName;
  final String engineVersion;
  final List<String> supportedFormats;
  final int maxFileSizeMb;
  final String? message;

  factory EngineHealthStatus.fromJson(Map<String, dynamic> json) {
    final status = (json['status'] as String?)?.trim().toLowerCase();
    final contractVersion = (json['contract_version'] as String?)?.trim() ?? '';
    final engineName = (json['engine_name'] as String?)?.trim() ?? '';
    final engineVersion = (json['engine_version'] as String?)?.trim() ?? '';
    if (contractVersion.isEmpty || engineName.isEmpty) {
      throw const FormatException(
        'Health response missing contract_version or engine_name.',
      );
    }

    final formatsRaw = json['supported_formats'];
    final formats = formatsRaw is List
        ? formatsRaw.map((e) => e.toString().toLowerCase()).toList()
        : const <String>['wav', 'mp3', 'flac', 'ogg'];

    return EngineHealthStatus(
      isHealthy: status == 'ok' || status == 'healthy',
      contractVersion: contractVersion,
      engineName: engineName,
      engineVersion: engineVersion.isEmpty ? '0.0.0' : engineVersion,
      supportedFormats: formats,
      maxFileSizeMb: (json['max_file_size_mb'] as num?)?.toInt() ?? 512,
      message: (json['message'] as String?)?.trim(),
    );
  }
}

class AnalysisOptions {
  const AnalysisOptions({
    this.minConfidence = 0.50,
    this.latitude,
    this.longitude,
    this.recordingDate,
  });

  final double minConfidence;
  final double? latitude;
  final double? longitude;
  final String? recordingDate;

  Map<String, dynamic> toJson() => {
        'min_confidence': minConfidence,
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
        if (recordingDate != null) 'recording_date': recordingDate,
      };
}

class AnalysisRequest {
  const AnalysisRequest({
    this.contractVersion = '1.0',
    required this.audioFileId,
    required this.audioPath,
    this.options = const AnalysisOptions(),
    this.metadata = const {},
  });

  final String contractVersion;
  final String audioFileId;
  final String audioPath;
  final AnalysisOptions options;
  final Map<String, dynamic> metadata;

  Map<String, dynamic> toJson() => {
        'contract_version': contractVersion,
        'audio_file_id': audioFileId,
        'audio_path': audioPath,
        'options': options.toJson(),
        'metadata': metadata,
      };
}

class DetectionSegmentDto {
  const DetectionSegmentDto({
    required this.segmentId,
    required this.startSec,
    required this.endSec,
    required this.classificationType,
    this.scientificName,
    this.gbifTaxonKey,
    required this.confidence,
    this.lowFreqHz,
    this.highFreqHz,
    this.metadata = const {},
  });

  final String segmentId;
  final double startSec;
  final double endSec;
  final DetectionClassification classificationType;
  final String? scientificName;
  final String? gbifTaxonKey;
  final double confidence;
  final int? lowFreqHz;
  final int? highFreqHz;
  final Map<String, dynamic> metadata;

  factory DetectionSegmentDto.fromJson(Map<String, dynamic> json) {
    final segmentId = (json['segment_id'] as String?)?.trim() ?? '';
    final startSec = (json['start_sec'] as num?)?.toDouble();
    final endSec = (json['end_sec'] as num?)?.toDouble();
    final classRaw = (json['classification_type'] as String?) ?? '';
    final confidence = (json['confidence'] as num?)?.toDouble();

    if (segmentId.isEmpty ||
        startSec == null ||
        endSec == null ||
        classRaw.isEmpty ||
        confidence == null) {
      throw const FormatException(
        'Detection segment missing required fields.',
      );
    }
    if (endSec <= startSec) {
      throw FormatException(
        'Detection "$segmentId" has invalid bounds ($startSec >= $endSec).',
      );
    }

    final metaRaw = json['metadata'];
    return DetectionSegmentDto(
      segmentId: segmentId,
      startSec: startSec,
      endSec: endSec,
      classificationType: DetectionClassification.fromWire(classRaw),
      scientificName: (json['scientific_name'] as String?)?.trim(),
      gbifTaxonKey: json['gbif_taxon_key']?.toString().trim(),
      confidence: confidence.clamp(0.0, 1.0),
      lowFreqHz: (json['low_freq_hz'] as num?)?.toInt(),
      highFreqHz: (json['high_freq_hz'] as num?)?.toInt(),
      metadata: metaRaw is Map<String, dynamic> ? metaRaw : const {},
    );
  }
}

class AnalysisResponse {
  const AnalysisResponse({
    required this.contractVersion,
    required this.engineName,
    required this.engineVersion,
    required this.audioFileId,
    required this.detections,
    this.metadata = const {},
  });

  final String contractVersion;
  final String engineName;
  final String engineVersion;
  final String audioFileId;
  final List<DetectionSegmentDto> detections;
  final Map<String, dynamic> metadata;

  factory AnalysisResponse.fromJson(Map<String, dynamic> json) {
    final contractVersion = (json['contract_version'] as String?)?.trim() ?? '';
    final engineName = (json['engine_name'] as String?)?.trim() ?? '';
    final engineVersion = (json['engine_version'] as String?)?.trim() ?? '';
    final audioFileId = (json['audio_file_id'] as String?)?.trim() ?? '';
    final detectionsRaw = json['detections'];

    if (contractVersion.isEmpty ||
        engineName.isEmpty ||
        audioFileId.isEmpty ||
        detectionsRaw is! List) {
      throw const FormatException(
        'AnalysisResponse missing required fields or detections list.',
      );
    }

    final detections = detectionsRaw
        .map((item) =>
            DetectionSegmentDto.fromJson(item as Map<String, dynamic>))
        .toList();
    final metaRaw = json['metadata'];

    return AnalysisResponse(
      contractVersion: contractVersion,
      engineName: engineName,
      engineVersion: engineVersion.isEmpty ? '0.0.0' : engineVersion,
      audioFileId: audioFileId,
      detections: detections,
      metadata: metaRaw is Map<String, dynamic> ? metaRaw : const {},
    );
  }
}

/// Abstract port for all audio-matching engines in Froggy Calls.
/// Implementations:
/// - `MockAudioAnalysisAdapter` (`v1.0` built-in offline default)
/// - `HttpAudioAnalysisAdapter` (`v1.0` stub / `v2.0` local ML sidecar)
abstract class AudioAnalysisPort {
  String get engineName;
  String get engineVersion;

  Future<EngineHealthStatus> checkHealth();
  Future<AnalysisResponse> analyzeAudio(AnalysisRequest request);
}
