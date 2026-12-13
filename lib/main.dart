import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:roadis/auth/services/session_storage.dart';
import 'package:roadis/core/api_config.dart';

import 'firebase_options.dart';

import 'routes/app_routes.dart';
import 'routes/app_pages.dart';

import 'auth/controllers/auth_controller.dart';

import 'package:roadis/modules/notification/services/local_notification_service.dart';
import 'package:roadis/modules/notification/services/notification_polling_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
<<<<<<< HEAD
  if (!await SessionStorage.initialize()) {
    _showStartupError(
      'Penyimpanan Sesi ROADIS',
      'Data sesi lama belum dapat dibersihkan. Tutup dan buka kembali aplikasi.',
    );
    return;
  }
  final configurationError = ApiConfig.configurationError;
  if (configurationError != null) {
    _showStartupError('Konfigurasi Backend ROADIS', configurationError);
    return;
  }
=======
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  await dotenv.load(fileName: '.env');
>>>>>>> 67c0f2f (Update google-services.json dengan SHA-1 release dan tambah firebase_options.dart)

  await GetStorage.init();
  await Firebase.initializeApp();
  await LocalNotificationService.initialize();

  NotificationPollingService.instance.start();

  Get.put(AuthController(), permanent: true);


  // Selalu jalankan splash screen (AppRoutes.onboarding) terlebih dahulu
  // OnboardingController akan mengarahkan:
  // - Jika sudah login: Splash Screen -> AppRoutes.main (melewati onboarding walkthrough)
  // - Jika belum login: Splash Screen -> AppRoutes.splash1 (onboarding walkthrough) -> Login
  runApp(
    const MyApp(
      initialRoute: AppRoutes.onboarding,
    ),
  );
}

void _showStartupError(String title, String message) {
  runApp(
    MaterialApp(
      title: 'Roadis',
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        appBar: AppBar(title: Text(title)),
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(message, textAlign: TextAlign.center),
            ),
          ),
        ),
      ),
    ),
  );
}

class MyApp extends StatelessWidget {
  final String initialRoute;

  const MyApp({super.key, required this.initialRoute});

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      title: 'Roadis',
      debugShowCheckedModeBanner: false,
      initialRoute: initialRoute,
      getPages: AppPages.pages,
    );
  }
}
