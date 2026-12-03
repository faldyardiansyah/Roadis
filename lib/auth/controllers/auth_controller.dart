import 'package:flutter/foundation.dart';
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

  static Future<void>? _googleInitialization;
  bool _googleLoginInProgress = false;

  bool get _supportsGoogleLogin =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void onInit() {
    super.onInit();
    user.value = SessionStorage.getUser(); // pulihkan sesi
  }

  static Future<void> _initGoogleSignIn() =>
      _googleInitialization ??= GoogleSignIn.instance.initialize(
        serverClientId: '1081510780391-d1bj5fpfs8hd25vf995b8btl3akov3ad.apps.googleusercontent.com',
      );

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

    showLoadingOverlay();

    LoginResult result;
    try {
      result = await _service.login(email: email, password: password);
      await SessionStorage.save(result.token, result.user, persist: rememberMe);
    } on AuthException catch (e) {
      hideLoadingOverlay();
      _error('Login Gagal', e.message);
      return;
    } catch (_) {
      hideLoadingOverlay();
      _error('Login Gagal', 'Sesi belum bisa disimpan. Coba lagi.');
      return;
    }

    user.value = result.user;
    loginEmailC.clear();
    loginPassC.clear();

    await Future.delayed(const Duration(milliseconds: 1000));
    hideLoadingOverlay();

    Get.offAllNamed(AppRoutes.main);

    showAwesomeSnackbar(
      title: 'Selamat Datang',
      message: 'Selamat datang kembali, ${result.user.nama}.',
      contentType: ContentType.success,
    );
  }

  Future<void> signInWithGoogle() async {
    if (_googleLoginInProgress) return;
    if (!_supportsGoogleLogin) {
      _error(
        'Login Google Gagal',
        'Login Google tersedia di aplikasi Android.',
      );
      return;
    }

    _googleLoginInProgress = true;
    LoginResult? session;
    String? errorMessage;
    var selectedGoogleAccount = false;
    showLoadingOverlay();
    try {
      await _initGoogleSignIn();
      final googleUser = await GoogleSignIn.instance.authenticate();
      selectedGoogleAccount = true;
      final idToken = googleUser.authentication.idToken;
      if (idToken == null || idToken.trim().isEmpty) {
        throw AuthException('Google tidak mengembalikan ID Token. Coba lagi.');
      }

      await FirebaseAuth.instance.signInWithCredential(
        GoogleAuthProvider.credential(idToken: idToken),
      );
      if (kDebugMode) debugPrint('ROADIS Google login: Firebase authenticated');

      final result = await _service.loginWithGoogle(idToken: idToken);
      await SessionStorage.save(result.token, result.user);
      session = result;
      if (kDebugMode) debugPrint('ROADIS Google login: ROADIS session saved');
    } on GoogleSignInException catch (e) {
      if (e.code != GoogleSignInExceptionCode.canceled) {
        errorMessage = 'Gagal masuk dengan Google. Coba lagi.';
      }
    } on AuthException catch (e) {
      errorMessage = e.message;
    } on FirebaseAuthException {
      errorMessage = 'Firebase gagal mengautentikasi akun Google. Coba lagi.';
    } catch (_) {
      errorMessage = 'Gagal masuk dengan Google. Coba lagi.';
    } finally {
      if (session == null && selectedGoogleAccount) {
        await _signOutIdentityProviders();
      }
      _googleLoginInProgress = false;
      hideLoadingOverlay();
    }

    if (errorMessage != null) _error('Login Google Gagal', errorMessage);
    if (session == null) return;

    user.value = session.user;
    Get.offAllNamed(AppRoutes.main);
    showAwesomeSnackbar(
      title: 'Selamat Datang',
      message: 'Selamat datang, ${session.user.nama}.',
      contentType: ContentType.success,
    );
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
    bool signedOut;
    try {
      await SessionStorage.clear();
      user.value = null;
      signedOut = await _signOutIdentityProviders();
    } finally {
      hideLoadingOverlay();
    }

    Get.offAllNamed(AppRoutes.login);
    if (!signedOut) {
      _error(
        'Logout Belum Lengkap',
        'Gagal mengakhiri sesi Firebase atau Google.',
      );
    }
  }

  Future<bool> _signOutIdentityProviders() async {
    var signedOut = true;
    try {
      await FirebaseAuth.instance.signOut();
    } catch (_) {
      signedOut = false;
    }
    if (_supportsGoogleLogin) {
      try {
        await _initGoogleSignIn();
        await GoogleSignIn.instance.signOut();
      } catch (_) {
        signedOut = false;
      }
    }
    return signedOut;
  }

  // Update foto profil lokal
  Future<void> updateLocalProfilePhoto(String url) async {
    final current = user.value;
    if (current == null) return;

    final updated = current.copyWith(profilPhoto: url);
    user.value = updated;

    await SessionStorage.updateUser(updated);
  }

  // Update nama di data lokal
  Future<void> updateLocalName(String newName) async {
    final current = user.value;
    if (current == null) return;

    final updated = current.copyWith(nama: newName);
    user.value = updated;

    await SessionStorage.updateUser(updated);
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
