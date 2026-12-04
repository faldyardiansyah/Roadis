import 'dart:convert';

import 'package:web/web.dart';

import '../models/user_model.dart';

// Legacy browser sessions are dropped during the upgrade.
Future<({String token, UserModel user})?> readLegacySession() async => null;

Future<void> scrubLegacySession() async {
  const box = 'GetStorage';
  final storage = window.localStorage;
  final value = storage.getItem(box);
  if (value == null) return;
  final Object? data;
  try {
    data = jsonDecode(value);
  } on FormatException {
    storage.removeItem(box);
    return;
  }
  if (data is! Map<String, dynamic>) {
    storage.removeItem(box);
  } else if (data.containsKey('token') || data.containsKey('user')) {
    data.remove('token');
    data.remove('user');
    storage.setItem(box, jsonEncode(data));
  }
}
