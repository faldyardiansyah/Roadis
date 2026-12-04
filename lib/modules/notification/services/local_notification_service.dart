import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:get_storage/get_storage.dart';

class LocalNotificationService {
  LocalNotificationService._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static final FlutterTts _tts = FlutterTts();

  static Future<void> initialize() async {
    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );

    const settings = InitializationSettings(android: androidSettings);

    await _plugin.initialize(settings: settings);

    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
  }

  static Future<void> showNotification({
    required int id,
    required String title,
    required String body,
    bool playSound = true,
    bool enableVibration = true,
  }) async {
    final channelId = 'roadis_notif_${playSound ? "s" : "n"}_${enableVibration ? "v" : "n"}';
    final channelName = playSound
        ? (enableVibration ? 'Notifikasi ROADIS' : 'Notifikasi ROADIS (Tanpa Getar)')
        : (enableVibration ? 'Notifikasi ROADIS (Senyap, Getar)' : 'Notifikasi ROADIS (Senyap)');

    final androidDetails = AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: 'Pemberitahuan laporan dan pesan ROADIS',
      importance: Importance.max,
      priority: Priority.high,
      playSound: playSound,
      enableVibration: enableVibration,
    );

    final details = NotificationDetails(android: androidDetails);

    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: details,
    );
  }

  /// Memainkan suara/notifikasi konfirmasi saat laporan berhasil dikirim
  /// sesuai preferensi pengguna di Pengaturan Notifikasi.
  static Future<void> notifyReportSent({
    required String reportId,
    required String title,
  }) async {
    final box = GetStorage();
    final semuaAktif = box.read('notif_semua') ?? true;
    final kirimAktif = box.read('notif_laporan_dikirim') ?? true;
    final suaraAktif = box.read('notif_suara') ?? true;
    final getarAktif = box.read('notif_getaran') ?? true;

    if (!semuaAktif || !kirimAktif) return;

    if (suaraAktif) {
      try {
        await _tts.setLanguage('id-ID');
        await _tts.setSpeechRate(0.46);
        await _tts.setPitch(1.05);
        await _tts.speak('Terima kasih, laporan Anda berhasil dikirim!');
      } catch (_) {
        await SystemSound.play(SystemSoundType.alert);
      }
    }
    if (getarAktif) {
      await HapticFeedback.mediumImpact();
    }

    final notifId = int.tryParse(reportId) ??
        DateTime.now().millisecondsSinceEpoch.remainder(100000);

    try {
      await showNotification(
        id: notifId,
        title: 'Laporan Terkirim (#RD-$reportId)',
        body: '$title berhasil dikirim dan menunggu verifikasi petugas.',
        playSound: suaraAktif,
        enableVibration: getarAktif,
      );
    } catch (_) {
      // Abaikan jika izin notifikasi sistem belum diberikan.
    }
  }
}
