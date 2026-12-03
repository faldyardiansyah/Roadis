import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:roadis/auth/services/auth_service.dart';
import 'package:roadis/core/api_config.dart';

const _googleToken = 'test-google-id-token';

Future<LoginResult> _login(MockClientHandler handler) => http.runWithClient(
  () => AuthService().loginWithGoogle(idToken: _googleToken),
  () => MockClient(handler),
);

Matcher _authFailure(String message) => throwsA(
  isA<AuthException>().having((error) => error.message, 'message', message),
);

void main() {
  test('sends the Google ID token and parses the ROADIS session', () async {
    final result = await _login((request) async {
      expect(request.method, 'POST');
      expect(request.url, Uri.parse('${ApiConfig.baseUrl}/auth/google'));
      expect(request.followRedirects, isFalse);
      expect(request.headers['content-type'], 'application/json');
      expect(jsonDecode(request.body), {'id_token': _googleToken});
      return http.Response(
        '{"status":"success","token":"test-roadis-jwt","user":{"id":8,"nama":"Warga Uji",'
        '"email":"warga@example.invalid","role":"warga"}}',
        200,
      );
    });
    expect(result.token, 'test-roadis-jwt');
    expect(result.user.id, 8);
    expect(result.user.role, 'warga');
  });

  test('rejects a successful HTTP response for a non-Warga profile', () async {
    await expectLater(
      _login(
        (_) async => http.Response(
          '{"status":"success","token":"synthetic-session","user":'
          '{"id":8,"nama":"Admin","email":"admin@example.invalid","role":"admin_pu"}}',
          200,
        ),
      ),
      _authFailure('Profil pada respons login ROADIS tidak valid.'),
    );
  });

  for (final (status, message) in [
    (400, 'Permintaan login Google tidak lengkap. Coba masuk lagi.'),
    (401, 'Token Google ditolak atau kedaluwarsa. Coba masuk lagi.'),
    (403, 'Login Google hanya untuk akun Warga. Gunakan email dan kata sandi.'),
    (500, 'Backend ROADIS gagal menyelesaikan login. Coba lagi nanti.'),
    (503, 'Login Google di Backend ROADIS belum tersedia. Hubungi pengelola.'),
  ]) {
    test(
      'shows a safe message for HTTP $status even for a non-JSON response',
      () {
        return expectLater(
          _login(
            (_) async => http.Response('<html>Internal details</html>', status),
          ),
          _authFailure(message),
        );
      },
    );
  }

  test('explains the Google-managed email requirement', () {
    return expectLater(
      _login(
        (_) async =>
            http.Response('{"code":"google_email_not_authoritative"}', 401),
      ),
      _authFailure(
        'Gunakan akun Gmail atau Google Workspace untuk login ROADIS.',
      ),
    );
  });

  test('reports connection refusal without disclosing socket details', () {
    return expectLater(
      _login(
        (_) async => throw const SocketException(
          'network detail',
          osError: OSError('refused', 111),
        ),
      ),
      _authFailure(
        'Koneksi ke Backend ROADIS ditolak. Pastikan Backend sedang berjalan.',
      ),
    );
  });

  test('reports a timeout separately', () {
    return expectLater(
      _login((_) async => throw TimeoutException('network detail')),
      _authFailure(
        'Backend ROADIS tidak merespons tepat waktu. Periksa jaringan lalu coba lagi.',
      ),
    );
  });

  test('rejects a successful response without a ROADIS token', () {
    return expectLater(
      _login(
        (_) async =>
            http.Response('{"status":"success","token":" ","user":{}}', 200),
      ),
      _authFailure('Respons login ROADIS tidak lengkap.'),
    );
  });
}
