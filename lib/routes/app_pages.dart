import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:roadis/modules/camera/screens/report_camera_screen.dart';
import 'package:roadis/modules/history/screens/detail_laporan_screen.dart';
import 'package:roadis/modules/main/screens/main_screen.dart';

import 'app_routes.dart';
import '../splash/onboarding_screen.dart';
import '../splash/splash_screen_1.dart';
import '../auth/screens/login_screen.dart';
import '../auth/screens/register_screen.dart';
import '../modules/maps/screens/maps_screen.dart';
import '../modules/notification/screens/notification_screen.dart';
import '../modules/profile/screens/bantuan_screen.dart';
import '../modules/profile/screens/pengaturan_akun_screen.dart';
import '../modules/profile/screens/pengaturan_notifikasi_screen.dart';

class AppPages {
  static final pages = [
    GetPage(
      name: AppRoutes.splash1,
      page: () => const SplashScreen1(),
      transition: Transition.fadeIn,
      transitionDuration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    ),
    GetPage(
      name: AppRoutes.onboarding,
      page: () => const OnboardingScreen(),
      transition: Transition.fadeIn,
      transitionDuration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    ),
    GetPage(
      name: AppRoutes.login,
      page: () => const LoginScreen(),
      transition: Transition.fadeIn,
      transitionDuration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    ),
    GetPage(
      name: AppRoutes.register,
      page: () => const RegisterScreen(),
      transition: Transition.fadeIn,
      transitionDuration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    ),
    GetPage(
      name: AppRoutes.main,
      page: () => const MainScreen(),
    ),
    GetPage(
      name: AppRoutes.maps,
      page: () => const MapScreen(),
    ),
    GetPage(
      name: AppRoutes.notifikasi,
      page: () => const NotificationScreen(),
    ),
    GetPage(
      name: AppRoutes.faq,
      page: () => const BantuanScreen(),
    ),
    GetPage(
      name: AppRoutes.reportCamera,
      page: () => ReportCameraScreen(),
    ),
    GetPage(
      name: AppRoutes.detailMaps,
      page: () => DetailLaporanScreen(
        laporan: Get.arguments,
      ),
    ),
    GetPage(
      name: AppRoutes.pengaturanAkun,
      page: () => const PengaturanAkunScreen(),
    ),
    GetPage(
      name: AppRoutes.pengaturanNotifikasi,
      page: () => const PengaturanNotifikasiScreen(),
    ),
  ];
}
