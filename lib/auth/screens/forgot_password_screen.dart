import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:roadis/auth/auth_validation.dart';
import 'package:roadis/auth/services/auth_service.dart';
import 'package:roadis/utils/app_colors.dart';
import 'package:roadis/utils/widgets/batik_patern.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, required this.initialEmail});

  final String initialEmail;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _service = AuthService();
  late final _email = TextEditingController(text: widget.initialEmail);
  final _otp = TextEditingController();
  final _password = TextEditingController();

  static final Map<String, DateTime> _cooldownUntilByEmail = {};

  String? _requestedEmail;
  String? _error;
  bool _busy = false;
  bool _obscurePassword = true;
  int _otpCooldownSeconds = 0;
  Timer? _otpCooldownTimer;

  @override
  void initState() {
    super.initState();
    final initialNormalized = widget.initialEmail.trim().toLowerCase();
    if (_remainingCooldownSeconds(initialNormalized) > 0) {
      _requestedEmail = initialNormalized;
    }
    _syncOtpCooldownForEmail(widget.initialEmail);
  }

  int _remainingCooldownSeconds(String email) {
    final key = email.trim().toLowerCase();
    final until = _cooldownUntilByEmail[key];
    if (until == null) return 0;
    final remaining = until.difference(DateTime.now()).inSeconds;
    if (remaining <= 0) {
      _cooldownUntilByEmail.remove(key);
      return 0;
    }
    return remaining;
  }

  void _syncOtpCooldownForEmail(String email) {
    _otpCooldownTimer?.cancel();
    final remaining = _remainingCooldownSeconds(email);
    if (mounted) {
      setState(() => _otpCooldownSeconds = remaining);
    } else {
      _otpCooldownSeconds = remaining;
    }
    if (remaining <= 0) return;
    _otpCooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final next = _remainingCooldownSeconds(_email.text);
      setState(() => _otpCooldownSeconds = next);
      if (next <= 0) {
        timer.cancel();
      }
    });
  }

  void _changeEmail(String value) {
    final normalized = value.trim().toLowerCase();
    final hasActiveOtp = _remainingCooldownSeconds(normalized) > 0;
    if (hasActiveOtp) {
      setState(() {
        _requestedEmail = normalized;
        _error = null;
      });
    } else if (normalized != _requestedEmail) {
      setState(() {
        _requestedEmail = null;
        _otp.clear();
        _error = null;
      });
    }
    _syncOtpCooldownForEmail(normalized);
  }

  Future<void> _sendOtp() async {
    final email = _email.text.trim();
    if (_busy || _remainingCooldownSeconds(email) > 0) {
      _syncOtpCooldownForEmail(email);
      return;
    }
    if (!GetUtils.isEmail(email)) {
      setState(() => _error = 'Masukkan alamat email yang valid.');
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _service.forgotPassword(email: email);
      if (!mounted) return;
      _cooldownUntilByEmail[email.toLowerCase()] =
          DateTime.now().add(const Duration(minutes: 10));
      setState(() {
        _requestedEmail = email.toLowerCase();
        _otp.clear();
      });
      _syncOtpCooldownForEmail(email);
    } on AuthException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resetPassword() async {
    if (_busy) return;
    final email = _email.text.trim();
    final otp = _otp.text;
    final password = _password.text;
    if (_requestedEmail != email.toLowerCase() || !isValidOtp(otp)) {
      setState(
        () => _error = 'Minta kode untuk email ini, lalu masukkan 6 digit OTP.',
      );
      return;
    }
    final passwordError = newPasswordError(password);
    if (passwordError != null) {
      setState(() => _error = passwordError);
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _service.resetPassword(
        email: email,
        otp: otp,
        newPassword: password,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on AuthException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _otpCooldownTimer?.cancel();
    _email.dispose();
    _otp.dispose();
    _password.dispose();
    super.dispose();
  }

  InputDecoration _fieldDecoration({
    required String hintText,
    required IconData prefixIcon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: GoogleFonts.plusJakartaSans(
        color: Colors.grey[400],
        fontSize: 14,
      ),
      prefixIcon: Padding(
        padding: const EdgeInsets.all(10),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.primaryColor.withOpacity(0.08),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            prefixIcon,
            color: AppColors.primaryColor,
            size: 20,
          ),
        ),
      ),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: Colors.grey[50],
      contentPadding: const EdgeInsets.symmetric(
        vertical: 16,
        horizontal: 16,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: Colors.grey.shade200),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: Colors.grey.shade200),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.primaryColor, width: 1.6),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final requested = _requestedEmail != null;
    final topInset = MediaQuery.of(context).padding.top;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.whiteColor,
        body: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: Column(
            children: [
              // Header tema ROADIS dengan gradient & BatikPattern
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      AppColors.primaryColor,
                      Color.lerp(AppColors.primaryColor, Colors.black, 0.30)!,
                    ],
                  ),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: IgnorePointer(
                        child: SizedBox(height: 210, child: BatikPattern()),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(24, topInset + 12, 24, 52),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          GestureDetector(
                            onTap: () => Navigator.of(context).maybePop(),
                            child: Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: Colors.white.withOpacity(0.25),
                                ),
                              ),
                              child: const Icon(
                                Icons.arrow_back_rounded,
                                color: Colors.white,
                                size: 22,
                              ),
                            ),
                          ).animate().fadeIn(duration: 350.ms),
                          const SizedBox(height: 24),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.lock_reset_rounded,
                                  color: Colors.white,
                                  size: 14,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Pemulihan Akun ROADIS',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ).animate().fadeIn(delay: 80.ms, duration: 350.ms),
                          const SizedBox(height: 12),
                          Text(
                            'Atur Ulang Kata Sandi',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: -0.5,
                            ),
                          ).animate().fadeIn(delay: 140.ms, duration: 350.ms),
                          const SizedBox(height: 8),
                          Text(
                            'Masukkan email akunmu untuk menerima kode OTP dan membuat kata sandi baru.',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13.8,
                              height: 1.5,
                              color: Colors.white.withOpacity(0.88),
                            ),
                          ).animate().fadeIn(delay: 200.ms, duration: 350.ms),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Konten form putih melengkung
              Transform.translate(
                offset: const Offset(0, -24),
                child: Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    color: AppColors.whiteColor,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(28),
                    ),
                  ),
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Alamat Email',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Colors.grey[800],
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _email,
                        enabled: !_busy,
                        onChanged: _changeEmail,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w500,
                        ),
                        cursorColor: AppColors.primaryColor,
                        decoration: _fieldDecoration(
                          hintText: 'nama@email.com',
                          prefixIcon: Icons.email_outlined,
                        ),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        height: 48,
                        child: OutlinedButton.icon(
                          onPressed: (_busy || _otpCooldownSeconds > 0)
                              ? null
                              : _sendOtp,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primaryColor,
                            side: BorderSide(
                              color: (_busy || _otpCooldownSeconds > 0)
                                  ? Colors.grey.shade300
                                  : AppColors.primaryColor,
                              width: 1.4,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon: const Icon(Icons.mail_outline_rounded, size: 19),
                          label: Text(
                            _otpCooldownSeconds > 0
                                ? 'Kirim Ulang OTP (${(_otpCooldownSeconds ~/ 60).toString().padLeft(2, '0')}:${(_otpCooldownSeconds % 60).toString().padLeft(2, '0')})'
                                : (requested
                                    ? 'Kirim Ulang OTP'
                                    : 'Kirim OTP ke Email'),
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      if (requested) ...[
                        const SizedBox(height: 18),
                        Semantics(
                          liveRegion: true,
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.lightIceBlue,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: AppColors.primaryColor.withOpacity(0.25),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  Icons.mark_email_read_rounded,
                                  color: AppColors.primaryColor,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    otpRequestMessage,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 12.8,
                                      height: 1.45,
                                      fontWeight: FontWeight.w500,
                                      color: AppColors.darkBlue,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ).animate().fadeIn(duration: 260.ms),
                        const SizedBox(height: 20),
                        Text(
                          'Kode OTP (6 Digit)',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Colors.grey[800],
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _otp,
                          enabled: !_busy,
                          keyboardType: TextInputType.number,
                          autofillHints: const [AutofillHints.oneTimeCode],
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(6),
                          ],
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 6,
                          ),
                          cursorColor: AppColors.primaryColor,
                          decoration: _fieldDecoration(
                            hintText: 'Masukkan 6 digit OTP',
                            prefixIcon: Icons.pin_outlined,
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'Kata Sandi Baru',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Colors.grey[800],
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _password,
                          enabled: !_busy,
                          obscureText: _obscurePassword,
                          autofillHints: const [AutofillHints.newPassword],
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w500,
                          ),
                          cursorColor: AppColors.primaryColor,
                          decoration: _fieldDecoration(
                            hintText: 'Minimal 6 karakter',
                            prefixIcon: Icons.lock_outline_rounded,
                            suffixIcon: IconButton(
                              tooltip: _obscurePassword
                                  ? 'Tampilkan kata sandi'
                                  : 'Sembunyikan kata sandi',
                              onPressed: _busy
                                  ? null
                                  : () => setState(
                                        () => _obscurePassword =
                                            !_obscurePassword,
                                      ),
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_rounded
                                    : Icons.visibility_off_rounded,
                                color: Colors.grey[500],
                                size: 20,
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (_error case final error?) ...[
                        const SizedBox(height: 16),
                        Semantics(
                          liveRegion: true,
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.redColorLight,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppColors.redColor.withOpacity(0.3),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.error_outline_rounded,
                                  color: AppColors.redColor,
                                  size: 19,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    error,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 12.8,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.redColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      if (_busy) ...[
                        const SizedBox(height: 16),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: const LinearProgressIndicator(
                            minHeight: 4,
                            color: AppColors.primaryColor,
                            backgroundColor: Color(0xFFE2E8F0),
                            semanticsLabel: 'Memproses permintaan OTP',
                          ),
                        ),
                      ],
                      const SizedBox(height: 22),
                      ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _otp,
                        builder: (context, value, _) {
                          final canSubmit =
                              !_busy && requested && isValidOtp(value.text);
                          return SizedBox(
                            height: 52,
                            child: ElevatedButton(
                              onPressed: canSubmit ? _resetPassword : null,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primaryColor,
                                foregroundColor: Colors.white,
                                disabledBackgroundColor: Colors.grey[300],
                                disabledForegroundColor: Colors.grey[600],
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              child: Text(
                                'Simpan Kata Sandi Baru',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      SizedBox(
                        height: 12 + MediaQuery.of(context).padding.bottom,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
