import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:get/get.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:awesome_snackbar_content/awesome_snackbar_content.dart';
import 'package:roadis/routes/app_routes.dart';
import 'package:roadis/utils/widgets/loading_overlay.dart';
import 'package:roadis/utils/widgets/show_snackbar.dart';

import '../auth_validation.dart';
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
  final registerOtpC = TextEditingController();

  final captchaId = ''.obs;
  final captchaQuestion = ''.obs;
  final isLoadingCaptcha = false.obs;
  final isRegistrationBusy = false.obs;
  final registerOtpEmail = ''.obs;
  final registerOtpCooldownSeconds = 0.obs;
  final Map<String, DateTime> _registerCooldownUntil = {};
  Timer? _otpCooldownTimer;

  Future<void> loadCaptcha() async {
    if (isRegistrationBusy.value) return;
    await _loadCaptcha();
  }

  Future<void> _loadCaptcha() async {
    if (isLoadingCaptcha.value) return;
    isLoadingCaptcha.value = true;
    captchaId.value = '';
    registerCaptchaC.clear();
    try {
      final res = await _service.getCaptcha();
      captchaId.value = res.captchaId;
      captchaQuestion.value = res.question;
    } catch (_) {
      captchaQuestion.value = 'Gagal memuat';
    } finally {
      isLoadingCaptcha.value = false;
    }
  }

  int _remainingCooldownSeconds(String email) {
    final until = _registerCooldownUntil[email.trim().toLowerCase()];
    if (until == null) return 0;
    final remaining = until.difference(DateTime.now()).inSeconds;
    if (remaining <= 0) {
      _registerCooldownUntil.remove(email.trim().toLowerCase());
      return 0;
    }
    return remaining;
  }

  void _syncOtpCooldownForEmail(String email) {
    _otpCooldownTimer?.cancel();
    final remaining = _remainingCooldownSeconds(email);
    registerOtpCooldownSeconds.value = remaining;
    if (remaining <= 0) return;
    _otpCooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      final next = _remainingCooldownSeconds(registerEmailC.text);
      registerOtpCooldownSeconds.value = next;
      if (next <= 0) {
        timer.cancel();
      }
    });
  }

  void clearRegisterOtp() {
    registerOtpEmail.value = '';
    registerOtpC.clear();
  }

  void registerEmailChanged(String value) {
    final normalized = value.trim().toLowerCase();
    if (_remainingCooldownSeconds(normalized) > 0) {
      registerOtpEmail.value = normalized;
    } else if (normalized != registerOtpEmail.value) {
      clearRegisterOtp();
    }
    _syncOtpCooldownForEmail(normalized);
  }

  Future<void> sendRegisterOtp() async {
    if (isRegistrationBusy.value || isLoadingCaptcha.value) return;
    final email = registerEmailC.text.trim();
    if (_remainingCooldownSeconds(email) > 0) {
      _syncOtpCooldownForEmail(email);
      return;
    }
    final challenge = captchaId.value;
    final answer = registerCaptchaC.text.trim();
    if (!GetUtils.isEmail(email)) {
      _error('OTP Gagal', 'Masukkan alamat email yang valid.');
      return;
    }
    if (challenge.isEmpty || answer.isEmpty) {
      _error('OTP Gagal', 'Isi jawaban verifikasi keamanan terlebih dahulu.');
      return;
    }

    isRegistrationBusy.value = true;
    try {
      await _service.sendRegisterOtp(
        email: email,
        captchaId: challenge,
        captchaAnswer: answer,
      );
      registerOtpC.clear();
      registerOtpEmail.value = email.toLowerCase();
      _registerCooldownUntil[email.toLowerCase()] =
          DateTime.now().add(const Duration(minutes: 10));
      _syncOtpCooldownForEmail(email);
    } on AuthException catch (error) {
      _error('OTP Gagal', error.message);
    } finally {
      await _loadCaptcha();
      isRegistrationBusy.value = false;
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
        clientId: '326638259992-p58j1dc3ng9bdrl0v3mn2md2bieqmlbn.apps.googleusercontent.com',
        serverClientId: '326638259992-j30gnnrje89bdm3aigp0cpviqofu39fo.apps.googleusercontent.com',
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

      final result = await _service.loginWithGoogle(idToken: idToken);
      await SessionStorage.save(result.token, result.user);
      session = result;
      if (kDebugMode) debugPrint('ROADIS Google login: ROADIS session saved');
    } on GoogleSignInException catch (e) {
      debugPrint('ROADIS GoogleSignInException: code=${e.code}, desc=${e.description}, details=${e.details}');
      final desc = (e.description ?? '').toLowerCase();
      if (e.code != GoogleSignInExceptionCode.canceled ||
          desc.contains('reauth') ||
          desc.contains('[16]')) {
        errorMessage =
            'Gagal masuk dengan Google. Pastikan akun Google di HP aktif lalu coba lagi.';
      }
    } on AuthException catch (e) {
      errorMessage = e.message;
    } catch (e) {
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
    if (isRegistrationBusy.value || isLoadingCaptcha.value) return;
    final name = nameC.text.trim();
    final email = registerEmailC.text.trim();
    final password = registerPassC.text;
    final otp = registerOtpC.text;
    final captchaAnswer = registerCaptchaC.text.trim();

    if (name.isEmpty || email.isEmpty || password.isEmpty) {
      _error('Gagal', 'Semua field wajib diisi.');
      return;
    }

    if (!GetUtils.isEmail(email)) {
      _error('Gagal', 'Format email tidak valid.');
      return;
    }

    final passwordError = newPasswordError(password);
    if (passwordError != null) {
      _error('Gagal', passwordError);
      return;
    }
    if (registerOtpEmail.value != email.toLowerCase() || !isValidOtp(otp)) {
      _error('Gagal', 'Minta kode untuk email ini, lalu masukkan 6 digit OTP.');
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

    isRegistrationBusy.value = true;
    try {
      final error = await _service.register(
        name: name,
        email: email,
        password: password,
        otp: otp,
        captchaId: captchaId.value,
        captchaAnswer: captchaAnswer,
      );
      if (error != null) {
        _error('Registrasi Gagal', error);
        await _loadCaptcha();
        return;
      }
    } finally {
      isRegistrationBusy.value = false;
    }

    nameC.clear();
    registerEmailC.clear();
    registerPassC.clear();
    registerCaptchaC.clear();
    clearRegisterOtp();

    Get.offAllNamed(AppRoutes.login);

    showAwesomeSnackbar(
      title: 'Berhasil',
      message: 'Akun berhasil dibuat, silakan masuk.',
      contentType: ContentType.success,
    );
  }

  Future<void> logout() async {
    showLoadingOverlay();
    var sessionCleared = true;
    try {
      await SessionStorage.clear();
    } catch (_) {
      sessionCleared = false;
    } finally {
      user.value = null;
    }
    final signedOut = await _signOutIdentityProviders();
    hideLoadingOverlay();

    Get.offAllNamed(AppRoutes.login);
    if (!sessionCleared || !signedOut) {
      _error(
        'Logout Belum Lengkap',
        sessionCleared
            ? 'Gagal mengakhiri sesi Firebase atau Google.'
            : 'Penyimpanan sesi belum dapat dibersihkan.',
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
    _otpCooldownTimer?.cancel();
    loginEmailC.dispose();
    loginPassC.dispose();
    nameC.dispose();
    registerEmailC.dispose();
    registerPassC.dispose();
    registerCaptchaC.dispose();
    registerOtpC.dispose();

    super.onClose();
  }
}
