import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:roadis/auth/models/user_model.dart';
import 'package:roadis/auth/services/auth_service.dart';
import 'package:roadis/auth/services/session_storage.dart';
import 'package:roadis/core/api_config.dart';

const _jwt = 'synthetic-roadis-jwt';
const _legacyJwt = 'synthetic-legacy-jwt';
const _email = 'warga@example.invalid';
final _user = UserModel(id: 8, nama: 'Warga Uji', email: _email, role: 'warga');

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;
  const secureChannel = MethodChannel('roadis/secure_session');
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  late Directory documents;
  late _MockSecureStorage secure;
  late bool documentsUnavailable;
  var getStorageOpened = false;

  File legacyFile(String extension) =>
      File('${documents.path}${Platform.pathSeparator}GetStorage.$extension');

  Future<void> seedLegacy({
    bool primary = true,
    String token = _legacyJwt,
    String? profile,
  }) async {
    for (final extension in [if (primary) 'gs', 'bak']) {
      await legacyFile(extension).writeAsString(
        jsonEncode({
          'token': token,
          'user': profile ?? jsonEncode(_user.toJson()),
          'notif_semua': false,
        }),
      );
    }
  }

  Future<void> expectLegacyClean() async {
    for (final extension in ['gs', 'bak']) {
      final file = legacyFile(extension);
      if (!await file.exists()) continue;
      final contents = jsonDecode(await file.readAsString()) as Map;
      expect(contents.containsKey('token'), isFalse);
      expect(contents.containsKey('user'), isFalse);
    }
  }

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    secure = _MockSecureStorage();
    documentsUnavailable = false;
    documents = await Directory.systemTemp.createTemp('roadis-session-test-');
    messenger.setMockMethodCallHandler(secureChannel, secure.handle);
    messenger.setMockMethodCallHandler(pathProvider, (call) async {
      expect(call.method, 'getApplicationDocumentsDirectory');
      if (documentsUnavailable) {
        throw PlatformException(code: 'test-documents-unavailable');
      }
      return documents.path;
    });
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(secureChannel, null);
    messenger.setMockMethodCallHandler(pathProvider, null);
    // GetStorage keeps its file handle open for the lifetime of the test isolate.
    if (!getStorageOpened || !Platform.isWindows) {
      await documents.delete(recursive: true);
    }
  });

  Future<LoginResult> login({bool google = false}) => http.runWithClient(
    () => google
        ? AuthService().loginWithGoogle(idToken: 'synthetic-google-id-token')
        : AuthService().login(email: _email, password: 'synthetic-password'),
    () => MockClient((request) async {
      final route = google ? '/auth/google' : '/login';
      expect(request.url, Uri.parse('${ApiConfig.baseUrl}$route'));
      expect(request.method, 'POST');
      final payload = google
          ? {'id_token': 'synthetic-google-id-token'}
          : {'email': _email, 'password': 'synthetic-password'};
      expect(jsonDecode(request.body), payload);
      return http.Response(
        jsonEncode({
          'status': 'success',
          'token': _jwt,
          'user': _user.toJson(),
        }),
        200,
      );
    }),
  );

  test('remember-me email session restores JWT and updated profile', () async {
    expect(await SessionStorage.initialize(), isTrue);
    final result = await login();
    await SessionStorage.save(result.token, result.user, persist: true);
    expect(secure.operations, ['read', 'write']);
    expect(jsonDecode(secure.record!)['token'], _jwt);
    expect(await documents.list().isEmpty, isTrue);

    await SessionStorage.updateUser(_user.copyWith(nama: 'Nama Baru'));
    expect(await SessionStorage.initialize(), isTrue);
    expect(SessionStorage.getToken(), _jwt);
    expect(SessionStorage.getUser()?.nama, 'Nama Baru');
  });

  test(
    'email session without remember-me performs no persistent write',
    () async {
      expect(await SessionStorage.initialize(), isTrue);
      secure.operations.clear();
      final result = await login();
      await SessionStorage.save(result.token, result.user, persist: false);
      await SessionStorage.updateUser(_user.copyWith(nama: 'Nama Sementara'));

      expect(SessionStorage.getToken(), _jwt);
      expect(SessionStorage.getUser()?.nama, 'Nama Sementara');
      expect(secure.operations, isEmpty);
      expect(secure.record, isNull);
      expect(await documents.list().isEmpty, isTrue);

      expect(await SessionStorage.initialize(), isTrue);
      expect(SessionStorage.getToken(), isNull);
      expect(SessionStorage.getUser(), isNull);
    },
  );

  test('temporary login removes an earlier persisted session', () async {
    await SessionStorage.initialize();
    await SessionStorage.save(_jwt, _user);
    secure.operations.clear();
    await SessionStorage.save('temporary-jwt', _user, persist: false);
    expect(secure.operations, ['delete']);
    expect(SessionStorage.getToken(), 'temporary-jwt');
    expect(secure.record, isNull);
    await SessionStorage.initialize();
    expect(SessionStorage.getToken(), isNull);
  });

  test(
    'logout deletes the secure record and clears the restored session',
    () async {
      await SessionStorage.initialize();
      await SessionStorage.save(_jwt, _user);
      await SessionStorage.clear();

      expect(secure.operations, ['read', 'write', 'delete']);
      expect(secure.record, isNull);
      expect(SessionStorage.getToken(), isNull);
      expect(SessionStorage.getUser(), isNull);
      await SessionStorage.initialize();
      expect(SessionStorage.getToken(), isNull);
    },
  );

  test(
    'migration writes the secure record before scrubbing both copies',
    () async {
      await seedLegacy();
      secure.onWrite = () {
        for (final extension in ['gs', 'bak']) {
          expect(
            legacyFile(extension).readAsStringSync(),
            contains(_legacyJwt),
          );
        }
      };

      expect(await SessionStorage.initialize(), isTrue);
      expect(SessionStorage.getToken(), _legacyJwt);
      expect(jsonDecode(secure.record!)['token'], _legacyJwt);
      await expectLegacyClean();
      for (final extension in ['gs', 'bak']) {
        expect(jsonDecode(await legacyFile(extension).readAsString()), {
          'notif_semua': false,
        });
      }

      await SessionStorage.clear();
      expect(await SessionStorage.initialize(), isTrue);
      expect(SessionStorage.getToken(), isNull);
      expect(secure.operations, ['read', 'write', 'delete', 'read']);
    },
  );

  test(
    'migration failure scrubs the legacy sources and stays signed out',
    () async {
      await seedLegacy();
      secure.failWrite = true;
      expect(await SessionStorage.initialize(), isTrue);
      expect(secure.operations, ['read', 'write', 'delete']);
      expect(secure.record, isNull);
      expect(SessionStorage.getToken(), isNull);
      await expectLegacyClean();
      secure.failWrite = false;
      expect(await SessionStorage.initialize(), isTrue);
      expect(SessionStorage.getToken(), isNull);
      expect(secure.operations.last, 'read');
    },
  );

  test('legacy backup alone cannot restore an older session', () async {
    await seedLegacy(primary: false);
    expect(await SessionStorage.initialize(), isTrue);
    expect(secure.operations, ['read']);
    expect(SessionStorage.getToken(), isNull);
    await expectLegacyClean();
  });

  test(
    'an existing secure record takes precedence over leftover legacy data',
    () async {
      await SessionStorage.initialize();
      await SessionStorage.save(_jwt, _user);
      await seedLegacy();
      secure.operations.clear();

      expect(await SessionStorage.initialize(), isTrue);
      expect(secure.operations, ['read']);
      expect(SessionStorage.getToken(), _jwt);
      await expectLegacyClean();
    },
  );

  test(
    'startup withholds the session when legacy storage cannot be cleaned',
    () async {
      await SessionStorage.initialize();
      await SessionStorage.save(_jwt, _user);
      await seedLegacy();
      documentsUnavailable = true;

      expect(await SessionStorage.initialize(), isFalse);
      expect(SessionStorage.getToken(), isNull);
      expect(secure.record, contains(_jwt));

      documentsUnavailable = false;
      expect(await SessionStorage.initialize(), isTrue);
      expect(SessionStorage.getToken(), _jwt);
      await expectLegacyClean();
    },
  );

  test('a malformed legacy profile and corrupt backup are discarded', () async {
    await seedLegacy(profile: '{"id":"invalid"}');
    await legacyFile('bak').writeAsString('malformed $_legacyJwt');
    expect(await SessionStorage.initialize(), isTrue);
    expect(secure.operations, ['read']);
    expect(SessionStorage.getToken(), isNull);
    await expectLegacyClean();
  });

  test(
    'secure read failure discards the record and suppresses migration',
    () async {
      await seedLegacy();
      secure.record = 'unreadable secure record';
      secure.failRead = true;
      expect(await SessionStorage.initialize(), isTrue);
      expect(secure.operations, ['read', 'delete']);
      expect(secure.record, isNull);
      expect(SessionStorage.getToken(), isNull);
      await expectLegacyClean();
    },
  );

  test('secure write failure gives login no plaintext fallback', () async {
    await SessionStorage.initialize();
    secure.failWrite = true;
    await expectLater(
      SessionStorage.save(_jwt, _user),
      throwsA(isA<PlatformException>()),
    );
    expect(secure.operations, ['read', 'write', 'delete']);
    expect(SessionStorage.getToken(), isNull);
    expect(secure.record, isNull);
    expect(await documents.list().isEmpty, isTrue);
  });

  test(
    'a failed delete clears RAM and retries before temporary login',
    () async {
      await SessionStorage.initialize();
      await SessionStorage.save(_jwt, _user);
      secure.failDelete = true;
      await expectLater(
        SessionStorage.clear(),
        throwsA(isA<PlatformException>()),
      );
      expect(SessionStorage.getToken(), isNull);
      await expectLater(
        SessionStorage.save('temporary-jwt', _user, persist: false),
        throwsA(isA<PlatformException>()),
      );
      expect(SessionStorage.getToken(), isNull);
      secure.failDelete = false;
      await SessionStorage.save('temporary-jwt', _user, persist: false);
      expect(SessionStorage.getToken(), 'temporary-jwt');
      expect(secure.record, isNull);
    },
  );

  test(
    'Google exchange restores the ROADIS JWT through secure storage',
    () async {
      await SessionStorage.initialize();
      final result = await login(google: true);
      await SessionStorage.save(result.token, result.user);
      expect(secure.record, contains(_jwt));
      expect(secure.record, isNot(contains('synthetic-google-id-token')));
      expect(await SessionStorage.initialize(), isTrue);
      expect(SessionStorage.getToken(), _jwt);
      expect(SessionStorage.getUser()?.role, 'warga');
    },
  );

  test(
    'GetStorage starts without session keys after migration and login',
    () async {
      await seedLegacy();
      expect(await SessionStorage.initialize(), isTrue);
      await GetStorage.init();
      getStorageOpened = true;
      await SessionStorage.save(_jwt, _user);
      final box = GetStorage();
      expect(box.hasData('token'), isFalse);
      expect(box.hasData('user'), isFalse);
      expect(box.read<bool>('notif_semua'), isFalse);
      await expectLegacyClean();
    },
  );
}

class _MockSecureStorage {
  String? record;
  bool failRead = false;
  bool failWrite = false;
  bool failDelete = false;
  void Function()? onWrite;
  final operations = <String>[];

  Future<Object?> handle(MethodCall call) async {
    operations.add(call.method);
    switch (call.method) {
      case 'read':
        if (failRead) throw PlatformException(code: 'test-read-failure');
        return record;
      case 'write':
        onWrite?.call();
        if (failWrite) throw PlatformException(code: 'test-write-failure');
        record = call.arguments as String;
      case 'delete':
        if (failDelete) throw PlatformException(code: 'test-delete-failure');
        record = null;
      default:
        fail('Unexpected secure storage operation');
    }
    return null;
  }
}
