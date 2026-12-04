import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_storage/get_storage.dart';
import 'package:roadis/modules/notification/services/local_notification_service.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  const tts = MethodChannel('flutter_tts');
  const notifications = MethodChannel(
    'dexterous.com/flutter/local_notifications',
  );
  late Directory directory;
  final speech = <MethodCall>[];
  final alerts = <MethodCall>[];

  setUpAll(() async {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    directory = await Directory.systemTemp.createTemp('roadis-report-tts-');
    messenger.setMockMethodCallHandler(pathProvider, (call) async {
      expect(call.method, 'getApplicationDocumentsDirectory');
      return directory.path;
    });
    await GetStorage.init();
  });

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    speech.clear();
    alerts.clear();
    final box = GetStorage();
    box.writeInMemory('notif_semua', true);
    box.writeInMemory('notif_laporan_dikirim', true);
    box.writeInMemory('notif_suara', true);
    box.writeInMemory('notif_getaran', false);
    messenger.setMockMethodCallHandler(tts, (call) async {
      speech.add(call);
      return 1;
    });
    messenger.setMockMethodCallHandler(notifications, (call) async {
      alerts.add(call);
      return null;
    });
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(tts, null);
    messenger.setMockMethodCallHandler(notifications, null);
  });

  tearDownAll(() async {
    messenger.setMockMethodCallHandler(pathProvider, null);
    // GetStorage keeps its file handle open until the test isolate exits.
    if (!Platform.isWindows) await directory.delete(recursive: true);
  });

  test(
    'report confirmation speaks in Indonesian and shows the alert',
    () async {
      await LocalNotificationService.notifyReportSent(
        reportId: '42',
        title: 'Jalan berlubang',
      );
      expect(speech.map((call) => call.method), [
        'setLanguage',
        'setSpeechRate',
        'setPitch',
        'speak',
      ]);
      expect(speech.first.arguments, 'id-ID');
      expect(speech.last.arguments, contains('laporan Anda berhasil dikirim'));
      expect(alerts, hasLength(1));
      expect(alerts.single.method, 'show');
      expect(alerts.single.arguments['id'], 42);
      expect(
        alerts.single.arguments['platformSpecifics'],
        containsPair('playSound', true),
      );
    },
  );

  test('mute skips speech but still shows the report confirmation', () async {
    GetStorage().writeInMemory('notif_suara', false);
    await LocalNotificationService.notifyReportSent(
      reportId: '42',
      title: 'Jalan berlubang',
    );
    expect(speech, isEmpty);
    expect(alerts, hasLength(1));
    expect(alerts.single.method, 'show');
    expect(
      alerts.single.arguments['platformSpecifics'],
      containsPair('playSound', false),
    );
  });

  test(
    'disabling report confirmations suppresses speech and notification',
    () async {
      GetStorage().writeInMemory('notif_laporan_dikirim', false);
      await LocalNotificationService.notifyReportSent(
        reportId: '42',
        title: 'Jalan berlubang',
      );
      expect(speech, isEmpty);
      expect(alerts, isEmpty);
    },
  );
}
