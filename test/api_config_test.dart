import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:roadis/auth/services/auth_service.dart';
import 'package:roadis/core/api_config.dart';

const _debugLan = 'http://192.168.32.1:8080/api';
const _https = 'https://backend.example.invalid/api';

Matcher _configurationError(String message) => throwsA(
  isA<FormatException>().having(
    (error) => error.message,
    'message',
    contains(message),
  ),
);

void main() {
  test(
    'debug uses the existing LAN fallback and accepts an explicit HTTP LAN URL',
    () {
      expect(ApiConfig.resolveBaseUrl(null, isDebug: true), _debugLan);
      expect(ApiConfig.resolveBaseUrl(_debugLan, isDebug: true), _debugLan);
    },
  );

  test('debug accepts an explicit HTTPS Backend', () {
    expect(ApiConfig.resolveBaseUrl(_https, isDebug: true), _https);
  });

  test('release accepts HTTPS and normalizes the trailing slash', () {
    expect(ApiConfig.resolveBaseUrl('$_https/', isDebug: false), _https);
  });

  test('release rejects HTTP including the default debug LAN address', () {
    expect(
      () => ApiConfig.resolveBaseUrl(_debugLan, isDebug: false),
      _configurationError('wajib menggunakan HTTPS'),
    );
  });

  test('release rejects missing, empty or blank API_BASE_URL', () {
    for (final value in [null, '', '   ']) {
      expect(
        () => ApiConfig.resolveBaseUrl(value, isDebug: false),
        _configurationError('API_BASE_URL belum diatur'),
      );
    }
  });

  test('both modes reject malformed URLs and unsupported URL components', () {
    for (final isDebug in [true, false]) {
      for (final value in [
        '/api',
        'https:///api',
        'ftp://backend.example.invalid/api',
        'https://backend.example.invalid:65536/api',
        'https://backend.example.invalid:abc/api',
        'https://bad host/api',
        'https://user:sample@backend.example.invalid/api',
        '$_https?param=1',
        '$_https#fragment',
      ]) {
        expect(
          () => ApiConfig.resolveBaseUrl(value, isDebug: isDebug),
          _configurationError('API_BASE_URL tidak valid'),
        );
      }
    }
  });

  test('password reset submits directly without following redirects', () async {
    await expectLater(
      http.runWithClient(
        () => AuthService().resetPassword(
          email: 'warga@example.invalid',
          otp: '123456',
          newPassword: 'synthetic-password',
        ),
        () => MockClient((request) async {
          expect(request.url, Uri.parse('${ApiConfig.baseUrl}/reset-password'));
          expect(request.followRedirects, isFalse);
          return http.Response(
            '{"status":"error"}',
            307,
            headers: {
              'location': 'http://redirect.example.invalid/api/reset-password',
            },
          );
        }),
      ),
      throwsA(
        isA<AuthException>().having(
          (error) => error.message,
          'message',
          'Kata sandi gagal diatur ulang. Coba lagi nanti.',
        ),
      ),
    );
  });
}
