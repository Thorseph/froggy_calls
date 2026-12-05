import 'package:dio/dio.dart';

import 'analysis_port.dart';

/// Local HTTP/REST adapter implementing `API_CONTRACT.md` Section 3 & 4.
///
/// Communicates with a local ML sidecar on `http://127.0.0.1:8765` (by default)
/// and maps every HTTP status code 1-to-1 into typed [AnalysisPortException]
/// instances.
class HttpAudioAnalysisAdapter implements AudioAnalysisPort {
  HttpAudioAnalysisAdapter({
    this.baseUrl = 'http://127.0.0.1:8765',
    Duration timeout = const Duration(seconds: 120),
    Dio? dio,
  }) : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: baseUrl,
                connectTimeout: const Duration(seconds: 5),
                receiveTimeout: timeout,
                sendTimeout: const Duration(seconds: 15),
                validateStatus: (status) => status != null && status < 600,
              ),
            );

  final String baseUrl;
  final Dio _dio;

  String _lastEngineName = 'http-audio-adapter';
  String _lastEngineVersion = '1.0.0';

  @override
  String get engineName => _lastEngineName;

  @override
  String get engineVersion => _lastEngineVersion;

  @override
  Future<EngineHealthStatus> checkHealth() async {
    try {
      final response = await _dio.get<dynamic>('$baseUrl/v1/health');
      final status = response.statusCode ?? 500;
      if (status != 200) {
        throw _mapErrorResponse(status, response.data);
      }
      final data = _asJsonMap(response.data);
      final health = EngineHealthStatus.fromJson(data);
      if (!health.contractVersion.startsWith('1.')) {
        throw AnalysisPortException(
          code: AnalysisPortErrorCode.contractVersionMismatch,
          message:
              'Engine reported contract_version "${health.contractVersion}", '
              'but Froggy Calls v1.0 requires "1.0".',
        );
      }
      _lastEngineName = health.engineName;
      _lastEngineVersion = health.engineVersion;
      return health;
    } on AnalysisPortException {
      rethrow;
    } on DioException catch (e) {
      throw _mapDioException(e);
    } on FormatException catch (e) {
      throw AnalysisPortException(
        code: AnalysisPortErrorCode.malformedResponse,
        message: 'Invalid health response payload: ${e.message}',
      );
    } catch (e) {
      throw AnalysisPortException(
        code: AnalysisPortErrorCode.malformedResponse,
        message: 'Unexpected error checking engine health: $e',
      );
    }
  }

  @override
  Future<AnalysisResponse> analyzeAudio(AnalysisRequest request) async {
    try {
      final response = await _dio.post<dynamic>(
        '$baseUrl/v1/analyze',
        data: request.toJson(),
        options: Options(
          headers: {
            'Content-Type': 'application/json',
            'X-Froggy-Contract-Version': request.contractVersion,
          },
        ),
      );

      final status = response.statusCode ?? 500;
      if (status != 200) {
        throw _mapErrorResponse(status, response.data);
      }

      final data = _asJsonMap(response.data);
      final parsed = AnalysisResponse.fromJson(data);
      if (!parsed.contractVersion.startsWith('1.')) {
        throw AnalysisPortException(
          code: AnalysisPortErrorCode.contractVersionMismatch,
          message:
              'Engine returned unsupported contract_version "${parsed.contractVersion}".',
        );
      }
      _lastEngineName = parsed.engineName;
      _lastEngineVersion = parsed.engineVersion;
      return parsed;
    } on AnalysisPortException {
      rethrow;
    } on DioException catch (e) {
      throw _mapDioException(e);
    } on FormatException catch (e) {
      throw AnalysisPortException(
        code: AnalysisPortErrorCode.malformedResponse,
        message: 'Invalid analysis response payload: ${e.message}',
      );
    } catch (e) {
      throw AnalysisPortException(
        code: AnalysisPortErrorCode.malformedResponse,
        message: 'Unexpected error parsing analysis response: $e',
      );
    }
  }

  Map<String, dynamic> _asJsonMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    throw const FormatException('Expected a JSON object body.');
  }

  AnalysisPortException _mapErrorResponse(int statusCode, dynamic rawBody) {
    String? wireCode;
    String? message;
    Map<String, dynamic> details = const {};

    if (rawBody is Map) {
      final errorObj = rawBody['error'];
      if (errorObj is Map) {
        wireCode = errorObj['code']?.toString();
        message = errorObj['message']?.toString();
        final rawDetails = errorObj['details'];
        if (rawDetails is Map) {
          details = Map<String, dynamic>.from(rawDetails);
        }
      }
    }

    final mapped = AnalysisPortErrorCode.fromHttpStatusAndWireCode(
      statusCode: statusCode,
      wireCode: wireCode,
    );

    return AnalysisPortException(
      code: mapped,
      message:
          message ?? 'Engine returned HTTP $statusCode (${mapped.wireCode}).',
      details: details,
    );
  }

  AnalysisPortException _mapDioException(DioException e) {
    if (e.response != null) {
      return _mapErrorResponse(e.response!.statusCode ?? 500, e.response!.data);
    }
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return AnalysisPortException(
          code: AnalysisPortErrorCode.engineTimeout,
          message: 'Analysis engine timed out before finishing.',
          details: {'dio_type': e.type.name},
        );
      case DioExceptionType.connectionError:
      case DioExceptionType.badCertificate:
      case DioExceptionType.cancel:
      case DioExceptionType.badResponse:
      case DioExceptionType.unknown:
        return AnalysisPortException(
          code: AnalysisPortErrorCode.engineUnreachable,
          message: 'Unable to reach local analysis engine at $baseUrl. '
              'Check Settings or switch to Mock Frog Matcher.',
          details: {'dio_type': e.type.name, 'detail': e.message},
        );
    }
  }
}
