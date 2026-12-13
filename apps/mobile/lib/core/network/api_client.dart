import 'package:dio/dio.dart';

import '../errors/app_failure.dart';

/// Calls Supabase Edge Functions and unwraps the standard envelope
/// `{success, data | error{code,message,retryable}, requestId}` (PRD §20.1).
class ApiClient {
  ApiClient({
    required Uri functionsUrl,
    required String anonKey,
    required this.accessToken,
    Dio? dio,
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               baseUrl: functionsUrl.toString(),
               connectTimeout: const Duration(seconds: 10),
               receiveTimeout: const Duration(seconds: 20),
               // Envelope errors are parsed below; don't throw on 4xx/5xx.
               validateStatus: (_) => true,
               headers: {'apikey': anonKey},
             ),
           ) {
    _anonKey = anonKey;
  }

  final Dio _dio;
  final String? Function() accessToken;
  late final String _anonKey;

  Future<Map<String, dynamic>> get(String fn) => _send('GET', fn, null, null);

  Future<Map<String, dynamic>> post(String fn, Map<String, dynamic> body, {String? idempotencyKey}) =>
      _send('POST', fn, body, idempotencyKey);

  Future<Map<String, dynamic>> _send(String method, String fn, Object? body, String? idempotencyKey) async {
    final token = accessToken() ?? _anonKey;
    final Response<dynamic> res;
    try {
      res = await _dio.request<dynamic>(
        '/$fn',
        data: body,
        options: Options(
          method: method,
          headers: {
            'authorization': 'Bearer $token',
            'idempotency-key': ?idempotencyKey,
          },
        ),
      );
    } on DioException catch (e) {
      if (e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.sendTimeout) {
        throw AppFailure.offline;
      }
      throw AppFailure.unknown;
    }
    return parseEnvelope(res.statusCode ?? 0, res.data);
  }

  /// Exposed for tests.
  static Map<String, dynamic> parseEnvelope(int status, Object? data) {
    if (data is! Map<String, dynamic>) throw AppFailure.unknown;
    final requestId = data['requestId'] as String?;
    if (data['success'] == true) {
      final d = data['data'];
      return d is Map<String, dynamic> ? d : <String, dynamic>{'value': d};
    }
    final err = data['error'];
    if (err is! Map<String, dynamic>) throw AppFailure.unknown;
    final fields = <String, String>{};
    final details = err['details'];
    if (details is Map<String, dynamic> && details['fields'] is List) {
      for (final f in details['fields'] as List<dynamic>) {
        if (f is Map<String, dynamic> && f['path'] is String && f['code'] is String) {
          fields[f['path'] as String] = f['code'] as String;
        }
      }
    }
    throw AppFailure(
      code: err['code'] is String ? err['code'] as String : 'INTERNAL',
      message: err['message'] is String ? err['message'] as String : AppFailure.unknown.message,
      retryable: err['retryable'] == true,
      fieldErrors: fields,
      requestId: requestId,
    );
  }
}
