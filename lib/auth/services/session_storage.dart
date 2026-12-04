import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/user_model.dart';
import 'legacy_session_storage.dart'
    if (dart.library.js_interop) 'legacy_session_storage_web.dart';

typedef _Session = ({String token, UserModel user});

class SessionStorage {
  static const _android = MethodChannel('roadis/secure_session');
  static const _key = 'roadis_session_v1';
  static const _platformStorage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
    mOptions: MacOsOptions(usesDataProtectionKeychain: false),
  );
  static Future<void> _pending = Future.value();
  static _Session? _session;
  static bool _mayHaveStoredSession = false;

  static bool get _usesAndroidKeystore =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Call before GetStorage.init(), which can recreate a legacy box from its backup.
  /// A false result means the legacy files could not be cleaned safely.
  static Future<bool> initialize() => _serialize(() async {
    _session = null;
    _mayHaveStoredSession = true;
    _Session? restored;
    var canMigrate = true;
    try {
      final value = await _readStoredSession();
      _mayHaveStoredSession = value != null;
      if (value != null) {
        final record = jsonDecode(value);
        restored = record is Map<String, dynamic>
            ? _decodeSession(record['token'], record['user'])
            : null;
        if (restored == null) throw const FormatException('Invalid session');
      }
    } catch (_) {
      canMigrate = false;
      await _discardStoredSession();
    }

    try {
      try {
        if (restored == null && canMigrate) {
          final legacy = await readLegacySession();
          if (legacy != null) {
            try {
              await _writeStoredSession(legacy);
              restored = legacy;
            } catch (_) {
              await _discardStoredSession();
            }
          }
        }
      } finally {
        await scrubLegacySession();
      }
    } catch (_) {
      return false;
    }

    _session = restored;
    return true;
  });

  static Future<void> save(
    String token,
    UserModel user, {
    bool persist = true,
  }) => _serialize(() async {
    _session = null;
    final session = (token: token, user: user);
    if (persist) {
      try {
        await _writeStoredSession(session);
      } catch (_) {
        await _discardStoredSession();
        rethrow;
      }
    } else {
      await _deleteStoredSession();
    }
    _session = session;
  });

  static String? getToken() => _session?.token;

  static UserModel? getUser() => _session?.user;

  static Future<void> updateUser(UserModel user) => _serialize(() async {
    final session = _session;
    if (session == null || session.user.id != user.id) return;
    final updated = (token: session.token, user: user);
    if (_mayHaveStoredSession) await _writeStoredSession(updated);
    _session = updated;
  });

  static Future<void> clear() => _serialize(() async {
    _session = null;
    await _deleteStoredSession();
  });

  static _Session? _decodeSession(Object? token, Object? user) {
    if (token is! String ||
        token.trim().isEmpty ||
        user is! Map<String, dynamic>) {
      return null;
    }
    final profile = UserModel.fromJson(user);
    if (profile.id <= 0) return null;
    return (token: token, user: profile);
  }

  static Future<String?> _readStoredSession() => _usesAndroidKeystore
      ? _android.invokeMethod<String>('read')
      : _platformStorage.read(key: _key);

  static Future<void> _writeStoredSession(_Session session) async {
    _mayHaveStoredSession = true;
    final record = jsonEncode({
      'token': session.token,
      'user': session.user.toJson(),
    });
    if (_usesAndroidKeystore) {
      await _android.invokeMethod<void>('write', record);
    } else {
      await _platformStorage.write(key: _key, value: record);
    }
  }

  static Future<void> _deleteStoredSession() async {
    if (!_mayHaveStoredSession) return;
    if (_usesAndroidKeystore) {
      await _android.invokeMethod<void>('delete');
    } else {
      await _platformStorage.delete(key: _key);
    }
    _mayHaveStoredSession = false;
  }

  static Future<void> _discardStoredSession() async {
    try {
      await _deleteStoredSession();
    } catch (_) {
      // Keep the pending deletion so a later logout or temporary login retries.
    }
  }

  static Future<T> _serialize<T>(Future<T> Function() action) {
    final operation = _pending.then((_) => action());
    _pending = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return operation;
  }
}
