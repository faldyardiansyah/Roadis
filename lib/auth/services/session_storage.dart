import 'dart:convert';

import 'package:get_storage/get_storage.dart';

import '../models/user_model.dart';

class SessionStorage {
  static final _box = GetStorage();
  static const _tokenKey = 'token';
  static const _userKey = 'user';
  static ({String token, UserModel user})? _temporarySession;

  static Future<void> save(
    String token,
    UserModel user, {
    bool persist = true,
  }) async {
    if (!persist) {
      await clear();
      _temporarySession = (token: token, user: user);
      return;
    }

    try {
      await _box.write(_userKey, jsonEncode(user.toJson()));
      await _box.write(_tokenKey, token);
      _temporarySession = null;
    } catch (_) {
      await clear();
      rethrow;
    }
  }

  static String? getToken() =>
      _temporarySession?.token ?? _box.read<String>(_tokenKey);

  static UserModel? getUser() {
    final temporary = _temporarySession;
    if (temporary != null) return temporary.user;
    if (getToken() == null) return null;

    final raw = _box.read<String>(_userKey);
    if (raw == null) return null;
    return UserModel.fromJson(jsonDecode(raw));
  }

  static Future<void> updateUser(UserModel user) async {
    final temporary = _temporarySession;
    if (temporary != null) {
      _temporarySession = (token: temporary.token, user: user);
    } else if (getToken() != null) {
      await _box.write(_userKey, jsonEncode(user.toJson()));
    }
  }

  static Future<void> clear() async {
    _temporarySession = null;
    await _box.remove(_tokenKey);
    await _box.remove(_userKey);
  }
}
