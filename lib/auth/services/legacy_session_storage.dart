import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/user_model.dart';

Future<({String token, UserModel user})?> readLegacySession() async {
  final directory = await getApplicationDocumentsDirectory();
  // A backup can contain a token removed from the primary file by logout.
  final data = await _readBox(_legacyFile(directory, 'gs'));
  final token = data?['token'];
  final user = data?['user'];
  if (token is! String || token.trim().isEmpty || user is! String) return null;
  try {
    final profile = UserModel.fromJson(
      jsonDecode(user) as Map<String, dynamic>,
    );
    return profile.id > 0 ? (token: token, user: profile) : null;
  } on FormatException {
    return null;
  } on TypeError {
    return null;
  }
}

Future<void> scrubLegacySession() async {
  final directory = await getApplicationDocumentsDirectory();
  try {
    await _scrub(_legacyFile(directory, 'bak'));
  } finally {
    await _scrub(_legacyFile(directory, 'gs'));
  }
}

File _legacyFile(Directory directory, String extension) =>
    File('${directory.path}${Platform.pathSeparator}GetStorage.$extension');

Future<void> _scrub(File file) async {
  final data = await _readBox(file);
  if (data == null) return;
  if (data.isEmpty || data.containsKey('token') || data.containsKey('user')) {
    data.remove('token');
    data.remove('user');
    // Flush the sanitized data directly, without a temporary plaintext copy.
    await file.writeAsString(jsonEncode(data), flush: true);
  }
}

Future<Map<String, dynamic>?> _readBox(File file) async {
  if (!await file.exists()) return null;
  try {
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) return {};
    final data = jsonDecode(utf8.decode(bytes));
    return data is Map<String, dynamic> ? data : {};
  } on FormatException {
    // Malformed files can still contain token bytes and must be sanitized.
    return {};
  }
}
