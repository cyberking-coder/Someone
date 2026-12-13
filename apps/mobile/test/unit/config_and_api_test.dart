import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:someone/core/config/app_config.dart';
import 'package:someone/core/errors/app_failure.dart';
import 'package:someone/core/network/api_client.dart';
import 'package:someone/features/auth/data/auth_repository.dart';

String fakeJwt(Map<String, Object> claims) {
  String b(Object o) => base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  return '${b({'alg': 'HS256'})}.${b(claims)}.c2lnbmF0dXJl';
}

void main() {
  group('AppConfig', () {
    final anon = fakeJwt({'role': 'anon', 'iss': 'supabase'});

    test('local config parses', () {
      final c = AppConfig.parse(env: 'local', supabaseUrl: 'http://10.0.2.2:54321', supabaseAnonKey: anon);
      expect(c.env, AppEnv.local);
      expect(c.functionsUrl.toString(), 'http://10.0.2.2:54321/functions/v1');
    });

    test('a service-role key is refused in every environment', () {
      for (final env in AppEnv.values) {
        expect(
          () => AppConfig.parse(
            env: env.name,
            supabaseUrl: 'https://x.supabase.co',
            supabaseAnonKey: fakeJwt({'role': 'service_role'}),
          ),
          throwsA(isA<ConfigException>()),
        );
      }
      expect(
        () => AppConfig.parse(env: 'local', supabaseUrl: 'http://x', supabaseAnonKey: 'sb_secret_${'x' * 30}'),
        throwsA(isA<ConfigException>()),
      );
    });

    test('production and staging require https', () {
      expect(
        () => AppConfig.parse(env: 'production', supabaseUrl: 'http://x.supabase.co', supabaseAnonKey: anon),
        throwsA(isA<ConfigException>()),
      );
      expect(
        AppConfig.parse(env: 'production', supabaseUrl: 'https://x.supabase.co', supabaseAnonKey: anon).isProduction,
        isTrue,
      );
    });

    test('missing values are reported', () {
      try {
        AppConfig.parse(env: '', supabaseUrl: '', supabaseAnonKey: '');
        fail('expected ConfigException');
      } on ConfigException catch (e) {
        expect(e.problems, hasLength(3));
      }
    });
  });

  group('envelope', () {
    test('success unwraps data', () {
      expect(
        ApiClient.parseEnvelope(202, {
          'success': true,
          'data': {'status': 'VERIFICATION_PENDING'},
          'requestId': 'r',
        }),
        {'status': 'VERIFICATION_PENDING'},
      );
    });

    test('error carries code, retryable and field errors', () {
      try {
        ApiClient.parseEnvelope(422, {
          'success': false,
          'error': {
            'code': 'VALIDATION_FAILED',
            'message': 'Some details need attention.',
            'retryable': false,
            'details': {
              'fields': [
                {'path': 'email', 'code': 'invalid_format'},
              ],
            },
          },
          'requestId': 'req-1',
        });
        fail('expected AppFailure');
      } on AppFailure catch (f) {
        expect(f.code, 'VALIDATION_FAILED');
        expect(f.fieldErrors, {'email': 'invalid_format'});
        expect(f.requestId, 'req-1');
      }
    });

    test('non-envelope responses become a generic failure', () {
      expect(
        () => ApiClient.parseEnvelope(502, '<html>Bad gateway</html>'),
        throwsA(predicate((e) => e is AppFailure && e.code == 'INTERNAL')),
      );
    });
  });

  group('auth error mapping', () {
    test('unknown user and wrong password look the same (no enumeration)', () {
      expect(mapAuthError('invalid_credentials', '400').message, mapAuthError('user_not_found', '400').message);
    });

    test('raw database messages never reach the UI', () {
      final f = mapPostgrestError('23505', 'duplicate key value violates unique constraint "profiles_pkey"');
      expect(f.code, 'INTERNAL');
      expect(f.message, isNot(contains('profiles')));
      expect(mapPostgrestError('P0001', 'ACCOUNT_RESTRICTED').code, 'ACCOUNT_RESTRICTED');
      expect(mapPostgrestError('P0001', 'SOMETHING_ELSE').code, 'INTERNAL');
    });
  });
}
