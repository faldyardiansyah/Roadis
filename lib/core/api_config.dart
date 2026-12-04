import 'package:flutter/foundation.dart';

class ApiConfig {
  static const _debugLanUrl = 'http://192.168.32.1:8080/api';
  static const _definedUrl = bool.hasEnvironment('API_BASE_URL')
      ? String.fromEnvironment('API_BASE_URL')
      : null;
  static final _configuration = _load();

  static String get baseUrl =>
      _configuration.url ?? (throw StateError(_configuration.error!));

  static String? get configurationError => _configuration.error;

  static ({String? url, String? error}) _load() {
    try {
      return (
        url: resolveBaseUrl(_definedUrl, isDebug: kDebugMode),
        error: null,
      );
    } on FormatException catch (error) {
      return (url: null, error: error.message);
    }
  }

  @visibleForTesting
  static String resolveBaseUrl(String? definedUrl, {required bool isDebug}) {
    final value = (definedUrl ?? (isDebug ? _debugLanUrl : '')).trim();
    if (value.isEmpty) {
      throw const FormatException(
        'API_BASE_URL belum diatur. Isi alamat Backend melalui --dart-define.',
      );
    }

    final uri = Uri.tryParse(value);
    if (uri == null ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.host.contains('%') ||
        uri.authority.contains('@') ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.hasPort && (uri.port < 1 || uri.port > 65535)) ||
        RegExp(r'[\s\\]').hasMatch(value) ||
        !const {'http', 'https'}.contains(uri.scheme)) {
      throw const FormatException(
        'API_BASE_URL tidak valid. Gunakan alamat Backend HTTP atau HTTPS tanpa kredensial, kueri, atau fragmen.',
      );
    }
    if (!isDebug && uri.scheme != 'https') {
      throw const FormatException(
        'API_BASE_URL wajib menggunakan HTTPS pada build non-debug.',
      );
    }

    return uri.toString().replaceFirst(RegExp(r'/+$'), '');
  }
}
