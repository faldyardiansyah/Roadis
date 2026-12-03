import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:roadis/auth/models/user_model.dart';

void main() {
  final profile = <String, dynamic>{
    'id': 42,
    'nama': 'Warga Uji',
    'email': 'fixture@example.invalid',
    'role': 'warga',
    'wilayah_id': 7,
    'profil_photo': 'https://example.invalid/profile.png',
  };

  test('restores the profile and role from the session JSON', () {
    final user = UserModel.fromJson(profile);
    final stored =
        jsonDecode(jsonEncode(user.toJson())) as Map<String, dynamic>;
    expect(UserModel.fromJson(stored).toJson(), profile);
  });

  test('preserves the role when changing the local profile', () {
    final user = UserModel.fromJson(profile);
    final updated = user.copyWith(nama: 'Nama Baru', profilPhoto: '');
    expect(updated.role, 'warga');
    expect(updated.nama, 'Nama Baru');
    expect(updated.profilPhoto, '');
  });

  test('restores older sessions with no stored role', () {
    final legacy = Map<String, dynamic>.of(profile)..remove('role');
    final user = UserModel.fromJson(legacy);
    expect(user.id, 42);
    expect(user.role, isNull);
  });
}
