import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:roadis/auth/models/user_model.dart';
import 'package:roadis/auth/services/session_storage.dart';
import 'package:roadis/main.dart';
import 'package:roadis/routes/app_routes.dart';
import 'package:roadis/splash/controllers/onboarding_controller.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  late Directory storageDirectory;

  setUpAll(() async {
    storageDirectory = await Directory.systemTemp.createTemp('roadis-storage-');
  });

  setUp(() async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(pathProvider, (
      call,
    ) async {
      if (call.method == 'getApplicationDocumentsDirectory') {
        return storageDirectory.path;
      }
      throw MissingPluginException(call.method);
    });

    await GetStorage.init();
    await GetStorage().erase();
  });

  tearDownAll(() async {
    // GetStorage keeps the box file open until the test process exits.
    if (!Platform.isWindows) await storageDirectory.delete(recursive: true);
  });

  test('Email login without remember-me keeps a temporary session', () async {
    final user = UserModel(
      id: 4,
      nama: 'Warga Uji',
      email: 'user@example.invalid',
    );
    await SessionStorage.save('previous-session', user);
    await SessionStorage.save('temporary-session', user, persist: false);

    expect(SessionStorage.getToken(), 'temporary-session');
    expect(SessionStorage.getUser()?.id, 4);
    expect(GetStorage().read<String>('token'), isNull);
    expect(GetStorage().read<String>('user'), isNull);

    await SessionStorage.updateUser(user.copyWith(nama: 'Uji Diperbarui'));
    expect(SessionStorage.getUser()?.nama, 'Uji Diperbarui');
    expect(GetStorage().read<String>('user'), isNull);

    await SessionStorage.clear();
    expect(SessionStorage.getToken(), isNull);
    expect(SessionStorage.getUser(), isNull);
  });

  test(
    'Persistent session keeps the storage keys used by Google login',
    () async {
      final user = UserModel(
        id: 5,
        nama: 'Uji Google',
        email: 'google@example.invalid',
      );
      await SessionStorage.save('persistent-session', user);
      expect(GetStorage().read<String>('token'), 'persistent-session');
      expect(SessionStorage.getUser()?.id, 5);
      await SessionStorage.updateUser(user.copyWith(nama: 'Google Diperbarui'));
      expect(GetStorage().read<String>('user'), contains('Google Diperbarui'));
      await SessionStorage.clear();
      expect(GetStorage().read<String>('token'), isNull);
    },
  );

  testWidgets('App menampilkan logo ROADIS pada onboarding', (tester) async {
    await _provideTestFonts(binding.defaultBinaryMessenger);
    try {
      expect(SessionStorage.getToken(), isNull);
      expect(SessionStorage.getUser(), isNull);
      await tester.pumpWidget(const MyApp(initialRoute: AppRoutes.onboarding));
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Image &&
              widget.image is AssetImage &&
              (widget.image as AssetImage).assetName ==
                  'assets/images/Logo-ROADIS.png',
        ),
        findsOneWidget,
      );
      expect(find.text('ROADIS'), findsNothing);
      expect(
        find.text('Sistem Cerdas\nInspeksi & Lapor\nKerusakan Jalan'),
        findsOneWidget,
      );
    } finally {
      // Let the delayed navigation run while the navigator is still mounted.
      await tester.pump(const Duration(milliseconds: 3200));
      await tester.pump(Duration.zero);
      await tester.pumpWidget(const SizedBox.shrink());
      if (Get.isRegistered<OnboardingController>()) {
        Get.delete<OnboardingController>();
      }
      Get.reset();
    }
  });
}

Future<void> _provideTestFonts(TestDefaultBinaryMessenger messenger) async {
  const assetChannel = BasicMessageChannel<String>(
    'flutter/assets',
    StringCodec(),
  );
  const manifestKey = 'AssetManifest.bin';
  const codec = StandardMessageCodec();
  const fontAliases = {
    'PlusJakartaSans-Medium.otf',
    'PlusJakartaSans-SemiBold.otf',
    'PlusJakartaSans-Bold.otf',
    'PlusJakartaSans-ExtraBold.otf',
  };
  final assets = codec.decodeMessage(
    await rootBundle.load(manifestKey),
  ) as Map<Object?, Object?>;
  final font = await rootBundle.load('fonts/MaterialIcons-Regular.otf');
  final manifest = codec.encodeMessage({
    ...assets,
    for (final alias in fontAliases)
      alias: [
        {'asset': alias},
      ],
  });

  // The smoke test checks the title with a bundled stand-in font.
  final allowRuntimeFetching = GoogleFonts.config.allowRuntimeFetching;
  GoogleFonts.config.allowRuntimeFetching = false;
  addTearDown(() {
    GoogleFonts.config.allowRuntimeFetching = allowRuntimeFetching;
    rootBundle.evict(manifestKey);
  });
  messenger.setMockMessageHandler(assetChannel.name, (message) async {
    final key = assetChannel.codec.decodeMessage(message);
    if (key == manifestKey) return manifest;
    if (fontAliases.contains(key)) return font;
    return messenger.delegate.send(assetChannel.name, message);
  });
}
