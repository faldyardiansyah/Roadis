import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:http/http.dart' as http;
import 'package:roadis/core/api_config.dart';
import 'package:roadis/core/backend_http.dart';

import '../models/user_model.dart';
import '../services/session_storage.dart';

const otpRequestMessage =
    'Jika alamat email memenuhi syarat, kode OTP akan dikirim.';

const _invalidOtpMessage =
    'Kode OTP salah, kedaluwarsa, atau sudah digunakan. Periksa kode atau minta kode baru.';
const _invalidCaptchaMessage =
    'Jawaban verifikasi keamanan salah atau kedaluwarsa. Isi soal yang baru.';
const _otpRequestLimit = 'Terlalu banyak permintaan OTP. Coba lagi nanti.';
const _otpAttemptLimit = 'Terlalu banyak percobaan OTP. Coba lagi nanti.';

class AuthException implements Exception {
  final String message;
  AuthException(this.message);
  @override
  String toString() => message;
}

class LoginResult {
  final String token;
  final UserModel user;
  LoginResult(this.token, this.user);
}

class AuthService {
  static const _headers = {'Content-Type': 'application/json'};

  Future<({String captchaId, String question})> getCaptcha() async {
    try {
      final res = await requestBackend(
        'GET',
        Uri.parse('${ApiConfig.baseUrl}/captcha'),
        headers: _headers,
      ).timeout(const Duration(seconds: 15));

      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200) {
        final data = body['data'] as Map<String, dynamic>;
        return (
          captchaId: data['captcha_id']?.toString() ?? '',
          question: data['question']?.toString() ?? '',
        );
      }
      throw AuthException(
        body['message']?.toString() ?? 'Gagal memuat CAPTCHA',
      );
    } on SocketException {
      throw AuthException('Tidak bisa terhubung ke server');
    } on http.ClientException {
      throw AuthException('Tidak bisa terhubung ke server');
    } on TimeoutException {
      throw AuthException('Koneksi timeout, coba lagi');
    } on FormatException {
      throw AuthException('Respons server tidak valid');
    }
  }

  Future<void> sendRegisterOtp({
    required String email,
    required String captchaId,
    required String captchaAnswer,
  }) async {
    await _post(
      '/register/send-otp',
      {
        'email': email,
        'captcha_id': captchaId,
        'captcha_answer': captchaAnswer,
      },
      expected: 200,
      otpError: (status, message) => switch (status) {
        400 => _invalidCaptchaMessage,
        409 => 'Email sudah terdaftar. Silakan masuk dengan akun Anda.',
        429 => _otpRequestLimit,
        _ => message.trim().isNotEmpty
            ? message
            : 'Permintaan kode OTP gagal. Coba lagi nanti.',
      },
    );
  }

  Future<void> forgotPassword({required String email}) async {
    await _post(
      '/forgot-password',
      {'email': email},
      expected: 200,
      otpError: (status, _) => status == 429
          ? _otpRequestLimit
          : 'Permintaan kode OTP gagal. Coba lagi nanti.',
    );
  }

  Future<void> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
  }) async {
    await _post(
      '/reset-password',
      {'email': email, 'otp': otp, 'new_password': newPassword},
      expected: 200,
      otpError: (status, _) => switch (status) {
        400 => _invalidOtpMessage,
        429 => _otpAttemptLimit,
        _ => 'Kata sandi gagal diatur ulang. Coba lagi nanti.',
      },
    );
  }

  Future<String?> register({
    required String name,
    required String email,
    required String password,
    required String otp,
    required String captchaId,
    required String captchaAnswer,
  }) async {
    try {
      await _post(
        '/register',
        {
          'name': name,
          'email': email,
          'password': password,
          'otp': otp,
          'captcha_id': captchaId,
          'captcha_answer': captchaAnswer,
        },
        expected: 201,
        otpError: (status, message) => switch (status) {
          400 when message.startsWith('Kode OTP') => _invalidOtpMessage,
          400 when message.contains('CAPTCHA') => _invalidCaptchaMessage,
          409 => 'Email sudah terdaftar. Silakan masuk atau gunakan email lain.',
          429 => _otpAttemptLimit,
          _ => message.trim().isNotEmpty
              ? message
              : 'Pendaftaran gagal. Periksa isian Anda atau coba lagi nanti.',
        },
      );
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (_) {
      return 'Terjadi kesalahan tak terduga.';
    }
  }

  Future<LoginResult> login({
    required String email,
    required String password,
  }) async {
    final body = await _post('/login', {
      'email': email,
      'password': password,
    }, expected: 200);

    return LoginResult(body['token'], UserModel.fromJson(body['user']));
  }

  Future<LoginResult> loginWithGoogle({required String idToken}) async {
    final client = http.Client();
    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}/auth/google');
      if (uri.host.isEmpty ||
          !const {'http', 'https'}.contains(uri.scheme) ||
          (kReleaseMode && uri.scheme != 'https')) {
        throw AuthException(
          'Login Google memerlukan alamat Backend yang aman.',
        );
      }
      final request = http.Request('POST', uri)
        ..followRedirects = false
        ..headers.addAll(_headers)
        ..body = jsonEncode({'id_token': idToken});

      final response = await client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw AuthException(_googleLoginFailure(response));
      }

      final body = jsonDecode(response.body);
      if (body is! Map<String, dynamic> ||
          body['status'] != 'success' ||
          body['token'] is! String ||
          (body['token'] as String).trim().isEmpty ||
          body['user'] is! Map<String, dynamic>) {
        throw AuthException('Respons login ROADIS tidak lengkap.');
      }
      final user = UserModel.fromJson(body['user']);
      if (user.id <= 0 || user.role != 'warga') {
        throw AuthException('Profil pada respons login ROADIS tidak valid.');
      }
      return LoginResult(body['token'], user);
    } on SocketException catch (e) {
      const refusedConnectionCodes = {
        61,
        111,
        10061,
      }; // macOS, Android/Linux, Windows.
      if (refusedConnectionCodes.contains(e.osError?.errorCode)) {
        throw AuthException(
          'Koneksi ke Backend ROADIS ditolak. Pastikan Backend sedang berjalan.',
        );
      }
      throw AuthException(
        'Backend ROADIS tidak dapat dijangkau. Periksa jaringan.',
      );
    } on http.ClientException {
      throw AuthException(
        'Backend ROADIS tidak dapat dijangkau. Periksa jaringan.',
      );
    } on TimeoutException {
      throw AuthException(
        'Backend ROADIS tidak merespons tepat waktu. Periksa jaringan lalu coba lagi.',
      );
    } on FormatException {
      throw AuthException('Respons login ROADIS tidak valid.');
    } on TypeError {
      throw AuthException('Profil pada respons login ROADIS tidak valid.');
    } finally {
      client.close();
    }
  }

  String _googleLoginFailure(http.Response response) {
    switch (response.statusCode) {
      case 400:
        return 'Permintaan login Google tidak lengkap. Coba masuk lagi.';
      case 401:
        try {
          final body = jsonDecode(response.body);
          if (body is Map<String, dynamic> &&
              body['code'] == 'google_email_not_authoritative') {
            return 'Gunakan akun Gmail atau Google Workspace untuk login ROADIS.';
          }
        } on FormatException {
          // Keep the HTTP status message when a proxy returns a non-JSON body.
        }
        return 'Token Google ditolak atau kedaluwarsa. Coba masuk lagi.';
      case 403:
        return 'Login Google hanya untuk akun Warga. Gunakan email dan kata sandi.';
      case 503:
        return 'Login Google di Backend ROADIS belum tersedia. Hubungi pengelola.';
      case >= 500:
        return 'Backend ROADIS gagal menyelesaikan login. Coba lagi nanti.';
      default:
        return 'Login Google gagal. Status HTTP ${response.statusCode}.';
    }
  }

  Future<Map<String, dynamic>> getProfile() async {
    final token = SessionStorage.getToken();

    if (token == null) {
      throw AuthException('Sesi login tidak ditemukan');
    }

    try {
      final res = await requestBackend(
        'GET',
        Uri.parse('${ApiConfig.baseUrl}/profile'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 15));

      final body = jsonDecode(res.body) as Map<String, dynamic>;

      if (res.statusCode == 200) {
        return body['data'] as Map<String, dynamic>;
      }

      throw AuthException(
        body['message']?.toString() ??
            body['error']?.toString() ??
            'Gagal mengambil profil',
      );
    } on SocketException {
      throw AuthException('Tidak bisa terhubung ke server');
    } on http.ClientException {
      throw AuthException('Tidak bisa terhubung ke server');
    } on TimeoutException {
      throw AuthException('Koneksi timeout, coba lagi');
    } on FormatException {
      throw AuthException('Respons server tidak valid');
    }
  }

  // Update nama profil ke backend
  Future<void> updateProfileName({required String name}) async {
    final token = SessionStorage.getToken();

    if (token == null) {
      throw AuthException('Sesi login tidak ditemukan');
    }

    try {
      final res = await requestBackend(
        'PUT',
        Uri.parse('${ApiConfig.baseUrl}/profile'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({'name': name}),
      ).timeout(const Duration(seconds: 15));

      final body = jsonDecode(res.body) as Map<String, dynamic>;

      if (res.statusCode == 200) {
        return;
      }

      throw AuthException(
        body['message']?.toString() ??
            body['error']?.toString() ??
            'Gagal memperbarui nama',
      );
    } on SocketException {
      throw AuthException('Tidak bisa terhubung ke server');
    } on http.ClientException {
      throw AuthException('Tidak bisa terhubung ke server');
    } on TimeoutException {
      throw AuthException('Koneksi timeout, coba lagi');
    } on FormatException {
      throw AuthException('Respons server tidak valid');
    }
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final token = SessionStorage.getToken();

    if (token == null) {
      throw AuthException('Sesi login tidak ditemukan');
    }

    try {
      final res = await requestBackend(
        'PUT',
        Uri.parse('${ApiConfig.baseUrl}/profile/password'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({
          'current_password': currentPassword,
          'new_password': newPassword,
        }),
      ).timeout(const Duration(seconds: 15));

      final body = jsonDecode(res.body) as Map<String, dynamic>;

      if (res.statusCode == 200) {
        return;
      }

      throw AuthException(
        body['message']?.toString() ??
            body['error']?.toString() ??
            'Gagal memperbarui kata sandi',
      );
    } on SocketException {
      throw AuthException('Tidak bisa terhubung ke server');
    } on http.ClientException {
      throw AuthException('Tidak bisa terhubung ke server');
    } on TimeoutException {
      throw AuthException('Koneksi timeout, coba lagi');
    } on FormatException {
      throw AuthException('Respons server tidak valid');
    }
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> payload, {
    required int expected,
    String Function(int status, String message)? otpError,
  }) async {
    try {
      final res = await requestBackend(
        'POST',
        Uri.parse('${ApiConfig.baseUrl}$path'),
        headers: _headers,
        body: jsonEncode(payload),
      ).timeout(const Duration(seconds: 15));

      if (otpError != null && res.statusCode != expected) {
        String message = '';
        try {
          final data = jsonDecode(res.body);
          if (data is Map<String, dynamic>) {
            message = (data['message'] ?? data['error'])?.toString() ?? '';
          }
        } on FormatException {
          // An intermediary can return a non-JSON response.
        }
        throw AuthException(otpError(res.statusCode, message));
      }

      final decoded = jsonDecode(res.body);
      if (decoded is! Map<String, dynamic> ||
          (otpError != null && decoded['status'] != 'success')) {
        throw AuthException('Respons server tidak valid');
      }
      final body = decoded;
      if (res.statusCode == expected) return body;
      throw AuthException(body['error']?.toString() ?? 'Terjadi kesalahan');
    } on SocketException {
      throw AuthException('Tidak bisa terhubung ke server');
    } on http.ClientException {
      throw AuthException('Tidak bisa terhubung ke server');
    } on TimeoutException {
      throw AuthException('Koneksi timeout, coba lagi');
    } on FormatException {
      throw AuthException('Respons server tidak valid');
    }
  }
}
