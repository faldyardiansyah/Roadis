
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:get/get.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:awesome_snackbar_content/awesome_snackbar_content.dart';
import 'package:roadis/routes/app_routes.dart';
import 'package:roadis/utils/widgets/loading_overlay.dart';
import 'package:roadis/utils/widgets/show_snackbar.dart';

import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../services/session_storage.dart';

class AuthController extends GetxController {
  final _service = AuthService();

  // Text controller login
  final loginEmailC = TextEditingController();
  final loginPassC = TextEditingController();

  // Text controller register
  final nameC = TextEditingController();
  final registerEmailC = TextEditingController();
  final registerPassC = TextEditingController();
  final registerCaptchaC = TextEditingController();

  final captchaId = ''.obs;
  final captchaQuestion = ''.obs;
  final isLoadingCaptcha = false.obs;

  Future<void> loadCaptcha() async {
    isLoadingCaptcha.value = true;
    try {
      final res = await _service.getCaptcha();
      captchaId.value = res.captchaId;
      captchaQuestion.value = res.question;
      registerCaptchaC.clear();
    } catch (_) {
      captchaQuestion.value = 'Gagal memuat';
    } finally {
      isLoadingCaptcha.value = false;
    }
  }

  final Rxn<UserModel> user = Rxn<UserModel>();

  // Flag untuk memastikan GoogleSignIn.instance hanya di-initialize sekali
  bool _isGoogleSignInInitialized = false;

  @override
  void onInit() {
    super.onInit();
    user.value = SessionStorage.getUser(); // pulihkan sesi
    _initGoogleSignIn();
  }

  Future<void> _initGoogleSignIn() async {
    if (_isGoogleSignInInitialized) return;

    await GoogleSignIn.instance.initialize(
      // Isi serverClientId dengan Web Client ID dari Firebase Console
      // (Authentication -> Sign-in method -> Google -> Web SDK configuration)
      // serverClientId: 'YOUR_WEB_CLIENT_ID.apps.googleusercontent.com',
    );

    _isGoogleSignInInitialized = true;
  }

  bool get isLoggedIn => SessionStorage.getToken() != null;

  void _error(String title, String message) {
    showAwesomeSnackbar(
      title: title,
      message: message,
      contentType: ContentType.failure,
    );
  }

  Future<void> login(bool rememberMe) async {
    final email = loginEmailC.text.trim();
    final password = loginPassC.text;

    if (email.isEmpty) {
      _error('Gagal', 'Email wajib diisi.');
      return;
    }

    if (!GetUtils.isEmail(email)) {
      _error('Gagal', 'Format email tidak valid.');
      return;
    }

    if (password.isEmpty) {
      _error('Gagal', 'Kata sandi wajib diisi.');
      return;
    }

    if (password.length < 6) {
      _error('Gagal', 'Kata sandi minimal 6 karakter.');
      return;
    }

    if (!rememberMe) {
      showAwesomeSnackbar(
        title: 'Perhatian',
        message: 'Silakan centang "Ingat saya" terlebih dahulu.',
        contentType: ContentType.warning,
      );
      return;
    }

    showLoadingOverlay();

    LoginResult result;
    try {
      result = await _service.login(
        email: email,
        password: password,
      );
    } on AuthException catch (e) {
      Get.back();
      _error('Login Gagal', e.message);
      return;
    }

    await SessionStorage.save(result.token, result.user);

    user.value = result.user;
    loginEmailC.clear();
    loginPassC.clear();

    await Future.delayed(const Duration(milliseconds: 1000));
    Get.back();

    Get.offAllNamed(AppRoutes.main);

    showAwesomeSnackbar(
      title: 'Selamat Datang',
      message: 'Selamat datang kembali, ${result.user.nama}.',
      contentType: ContentType.success,
    );
  }

  Future<void> signInWithGoogle() async {
    try {
      showLoadingOverlay();

      await _initGoogleSignIn();

      // Pengganti googleSignIn.signIn() di v7.2.0
      final GoogleSignInAccount googleUser =
          await GoogleSignIn.instance.authenticate();

      // googleUser.authentication sekarang synchronous di v7.2.0
      final GoogleSignInAuthentication googleAuth =
          googleUser.authentication;

      final OAuthCredential credential =
          GoogleAuthProvider.credential(
        idToken: googleAuth.idToken,
      );

      final UserCredential userCredential =
          await FirebaseAuth.instance.signInWithCredential(credential);

      final String? idToken =
          googleAuth.idToken ?? await userCredential.user?.getIdToken();

      if (idToken == null) {
        Get.back();
        _error(
          'Login Gagal',
          'Gagal mendapatkan token autentikasi Google.',
        );
        return;
      }

      final result = await _service.loginWithGoogle(
        idToken: idToken,
      );

      await SessionStorage.save(result.token, result.user);
      user.value = result.user;

      Get.back();
      Get.offAllNamed(AppRoutes.main);

      showAwesomeSnackbar(
        title: 'Selamat Datang',
        message: 'Selamat datang, ${result.user.nama}.',
        contentType: ContentType.success,
      );
    } on GoogleSignInException catch (e) {
      Get.back();

      // Jika user menekan tombol batal/back saat popup akun Google muncul,
      // abaikan saja.
      if (e.code == GoogleSignInExceptionCode.canceled) {
        return;
      }

      _error(
        'Login Google Gagal',
        e.description ?? e.code.name,
      );
    } on AuthException catch (e) {
      Get.back();
      _error('Login Gagal', e.message);
    } catch (e) {
      Get.back();
      _error('Login Google Gagal', e.toString());
    }
  }

  Future<void> register(bool agreeTerms) async {
    final name = nameC.text.trim();
    final email = registerEmailC.text.trim();
    final password = registerPassC.text;
    final captchaAnswer = registerCaptchaC.text.trim();

    if (name.isEmpty || email.isEmpty || password.isEmpty) {
      _error('Gagal', 'Semua field wajib diisi.');
      return;
    }

    if (!GetUtils.isEmail(email)) {
      _error('Gagal', 'Format email tidak valid.');
      return;
    }

    if (password.length < 6) {
      _error('Gagal', 'Kata sandi minimal 6 karakter.');
      return;
    }
    if (captchaId.value.isEmpty || captchaAnswer.isEmpty) {
      _error('Gagal', 'Silakan isi jawaban verifikasi keamanan.');
      return;
    }

    if (!agreeTerms) {
      showAwesomeSnackbar(
        title: 'Perhatian',
        message: 'Setujui Syarat & Ketentuan terlebih dahulu.',
        contentType: ContentType.warning,
      );
      return;
    }

    showLoadingOverlay();

    final error = await _service.register(
      name: name,
      email: email,
      password: password,
      captchaId: captchaId.value,
      captchaAnswer: captchaAnswer,
    );

    if (error != null) {
      Get.back();
      _error('Registrasi Gagal', error);
      await loadCaptcha();
      return;
    }

    await Future.delayed(const Duration(milliseconds: 1500));

    nameC.clear();
    registerEmailC.clear();
    registerPassC.clear();
    registerCaptchaC.clear();

    Get.back();
    Get.offAllNamed(AppRoutes.login);

    showAwesomeSnackbar(
      title: 'Berhasil',
      message: 'Akun berhasil dibuat, silakan masuk.',
      contentType: ContentType.success,
    );
  }

  Future<void> logout() async {
    showLoadingOverlay();

    await SessionStorage.clear();
    await FirebaseAuth.instance.signOut();

    if (_isGoogleSignInInitialized) {
      await GoogleSignIn.instance.signOut();
    }

    user.value = null;

    await Future.delayed(const Duration(milliseconds: 800));

    Get.back();
    Get.offAllNamed(AppRoutes.login);
  }

  // Update foto profil lokal
  Future<void> updateLocalProfilePhoto(String url) async {
    final current = user.value;
    if (current == null) return;

    final updated = current.copyWith(profilPhoto: url);
    user.value = updated;

    final token = SessionStorage.getToken();
    if (token != null) {
      await SessionStorage.save(token, updated);
    }
  }

  // Update nama di data lokal
  Future<void> updateLocalName(String newName) async {
    final current = user.value;
    if (current == null) return;

    final updated = current.copyWith(nama: newName);
    user.value = updated;

    final token = SessionStorage.getToken();
    if (token != null) {
      await SessionStorage.save(token, updated);
    }
  }

  Future<String?> updateName(String newName) async {
    final name = newName.trim();

    if (name.isEmpty) {
      return 'Nama lengkap wajib diisi.';
    }

    try {
      await _service.updateProfileName(name: name);
      await updateLocalName(name);

      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (_) {
      return 'Terjadi kesalahan saat memperbarui nama.';
    }
  }

  Future<String?> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      await _service.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
      );

      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (_) {
      return 'Terjadi kesalahan saat memperbarui kata sandi.';
    }
  }

  Future<String?> getProfileWilayah() async {
    try {
      final profile = await _service.getProfile();
      final wilayahData = profile['wilayah'];

      if (wilayahData == null) {
        return null;
      }

      return wilayahData['nama']?.toString();
    } on AuthException {
      return null;
    } catch (_) {
      return null;
    }
  }

  // Mengambil informasi keamanan akun
  Future<Map<String, dynamic>?> getSecurityInfo() async {
    try {
      final profile = await _service.getProfile();

      return {
        'last_login_at': profile['last_login_at'],
        'password_changed_at': profile['password_changed_at'],
      };
    } on AuthException {
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  void onClose() {
    loginEmailC.dispose();
    loginPassC.dispose();
    nameC.dispose();
    registerEmailC.dispose();
    registerPassC.dispose();

    super.onClose();
  }
}
