import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:roadis/auth/auth_validation.dart';
import 'package:roadis/auth/controllers/auth_controller.dart';
import 'package:roadis/auth/services/auth_service.dart' show otpRequestMessage;
import 'package:roadis/utils/app_colors.dart';
import 'package:roadis/utils/widgets/batik_patern.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _c = Get.find<AuthController>();
  bool _isPasswordVisible = false;
  bool _agreeTerms = false;

  @override
  void initState() {
    super.initState();
    _c.clearRegisterOtp();
    _c.loadCaptcha();
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;

    final page = AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.whiteColor,
        body: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: Column(
            children: [
              // header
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
                    // Pita batik tipis
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: IgnorePointer(
                        child: SizedBox(height: 200, child: BatikPattern()),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(24, topInset + 12, 24, 56),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Tombol kembali bergaya kaca
                          GestureDetector(
                            onTap: () => Get.back(),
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
                          ).animate().fadeIn(duration: 400.ms),

                          const SizedBox(height: 28),

                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              'Roadis',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ).animate().fadeIn(delay: 100.ms, duration: 500.ms),

                          const SizedBox(height: 14),

                          Text(
                                'Buat Akun Roadis',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 28,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  letterSpacing: 0.2,
                                ),
                              )
                              .animate()
                              .fadeIn(delay: 150.ms, duration: 600.ms)
                              .slideX(
                                begin: -0.08,
                                end: 0,
                                delay: 150.ms,
                                duration: 600.ms,
                                curve: Curves.easeOutCubic,
                              ),

                          const SizedBox(height: 8),

                          Text(
                                'Bergabung bersama ribuan warga Indramayu untuk infrastruktur yang lebih baik.',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 14,
                                  height: 1.5,
                                  fontWeight: FontWeight.w400,
                                  color: Colors.white.withOpacity(0.85),
                                ),
                              )
                              .animate()
                              .fadeIn(delay: 250.ms, duration: 600.ms)
                              .slideX(
                                begin: -0.08,
                                end: 0,
                                delay: 250.ms,
                                duration: 600.ms,
                                curve: Curves.easeOutCubic,
                              ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // kartu form
              Transform.translate(
                offset: const Offset(0, -28),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(32),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildInputField(
                            label: 'Nama Lengkap',
                            hintText: 'Masukkan nama lengkap Anda',
                            prefixIcon: Icons.person_outline_rounded,
                            controller: _c.nameC,
                          )
                          .animate()
                          .fadeIn(delay: 300.ms, duration: 500.ms)
                          .slideY(
                            begin: 0.15,
                            end: 0,
                            delay: 300.ms,
                            duration: 500.ms,
                            curve: Curves.easeOutCubic,
                          ),

                      const SizedBox(height: 18),

                      _buildInputField(
                            label: 'Email',
                            hintText: 'Masukkan email Anda',
                            prefixIcon: Icons.alternate_email_rounded,
                            controller: _c.registerEmailC,
                            keyboardType: TextInputType.emailAddress,
                            onChanged: _c.registerEmailChanged,
                          )
                          .animate()
                          .fadeIn(delay: 380.ms, duration: 500.ms)
                          .slideY(
                            begin: 0.15,
                            end: 0,
                            delay: 380.ms,
                            duration: 500.ms,
                            curve: Curves.easeOutCubic,
                          ),

                      const SizedBox(height: 18),

                      _buildInputField(
                            label: 'Kata Sandi',
                            hintText: 'Masukkan kata sandi Anda',
                            prefixIcon: Icons.lock_outline_rounded,
                            controller: _c.registerPassC,
                            isPassword: true,
                          )
                          .animate()
                          .fadeIn(delay: 460.ms, duration: 500.ms)
                          .slideY(
                            begin: 0.15,
                            end: 0,
                            delay: 460.ms,
                            duration: 500.ms,
                            curve: Curves.easeOutCubic,
                          ),

                      const SizedBox(height: 18),

                      // Verifikasi keamanan (CAPTCHA)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.verified_user_outlined,
                                  size: 16,
                                  color: AppColors.primaryColor,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Verifikasi Keamanan',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF0F172A),
                                  ),
                                ),
                                const Spacer(),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.lightIceBlue,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    'Anti-Bot',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.primaryColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Obx(() {
                                  final loading = _c.isLoadingCaptcha.value;
                                  final q = _c.captchaQuestion.value;
                                  return Container(
                                    height: 46,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.lightIceBlue,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: AppColors.primaryColor
                                            .withOpacity(0.22),
                                      ),
                                    ),
                                    alignment: Alignment.center,
                                    child: loading
                                        ? const SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: AppColors.primaryColor,
                                            ),
                                          )
                                        : Text(
                                            q.isEmpty ? '...' : q,
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w800,
                                              color: AppColors.primaryColor,
                                              letterSpacing: 0.5,
                                            ),
                                          ),
                                  );
                                }),
                                const SizedBox(width: 6),
                                InkWell(
                                  onTap: _c.loadCaptcha,
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    width: 42,
                                    height: 46,
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: const Color(0xFFE2E8F0),
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.refresh_rounded,
                                      size: 20,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: SizedBox(
                                    height: 46,
                                    child: TextField(
                                      controller: _c.registerCaptchaC,
                                      keyboardType: TextInputType.number,
                                      textAlign: TextAlign.center,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: const Color(0xFF0F172A),
                                      ),
                                      decoration: InputDecoration(
                                        hintText: 'Jawaban',
                                        hintStyle: GoogleFonts.plusJakartaSans(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w500,
                                          color: const Color(0xFF94A3B8),
                                        ),
                                        filled: true,
                                        fillColor: Colors.white,
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              horizontal: 12,
                                            ),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          borderSide: const BorderSide(
                                            color: Color(0xFFE2E8F0),
                                          ),
                                        ),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          borderSide: const BorderSide(
                                            color: Color(0xFFE2E8F0),
                                          ),
                                        ),
                                        focusedBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          borderSide: const BorderSide(
                                            color: AppColors.primaryColor,
                                            width: 1.5,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ).animate().fadeIn(delay: 500.ms, duration: 500.ms),

                      const SizedBox(height: 18),

                      // Syarat & ketentuan
                      GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () =>
                                setState(() => _agreeTerms = !_agreeTerms),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  margin: const EdgeInsets.only(top: 1),
                                  width: 22,
                                  height: 22,
                                  decoration: BoxDecoration(
                                    color: _agreeTerms
                                        ? AppColors.primaryColor
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(7),
                                    border: Border.all(
                                      color: _agreeTerms
                                          ? AppColors.primaryColor
                                          : Colors.grey.shade400,
                                      width: 1.5,
                                    ),
                                  ),
                                  child: _agreeTerms
                                      ? const Icon(
                                          Icons.check_rounded,
                                          size: 16,
                                          color: Colors.white,
                                        )
                                      : null,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: RichText(
                                    text: TextSpan(
                                      text: 'Saya setuju dengan',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 13.5,
                                        height: 1.5,
                                        fontWeight: FontWeight.w400,
                                        color: Colors.grey[700],
                                      ),
                                      children: [
                                        TextSpan(
                                          text: ' Syarat & Ketentuan',
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.primaryColor,
                                          ),
                                        ),
                                        const TextSpan(text: ' dan'),
                                        TextSpan(
                                          text: ' Kebijakan Privasi',
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.primaryColor,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          )
                          .animate()
                          .fadeIn(delay: 540.ms, duration: 500.ms)
                          .slideY(
                            begin: 0.1,
                            end: 0,
                            delay: 540.ms,
                            duration: 500.ms,
                            curve: Curves.easeOutCubic,
                          ),

                      const SizedBox(height: 18),
                      Obx(() {
                        final requested = _c.registerOtpEmail.value.isNotEmpty;
                        final busy = _c.isRegistrationBusy.value;
                        final cooldown = _c.registerOtpCooldownSeconds.value;
                        final canSend =
                            !busy &&
                            !_c.isLoadingCaptcha.value &&
                            _c.captchaId.value.isNotEmpty &&
                            cooldown == 0;
                        final minutes = (cooldown ~/ 60).toString().padLeft(2, '0');
                        final seconds = (cooldown % 60).toString().padLeft(2, '0');
                        final buttonLabel = cooldown > 0
                            ? 'Kirim Ulang OTP ($minutes:$seconds)'
                            : (requested
                                ? 'Kirim Ulang OTP'
                                : 'Kirim OTP ke Email');
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                              height: 48,
                              child: OutlinedButton.icon(
                                onPressed: canSend
                                    ? () {
                                        FocusScope.of(context).unfocus();
                                        _c.sendRegisterOtp();
                                      }
                                    : null,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.primaryColor,
                                  side: BorderSide(
                                    color: canSend
                                        ? AppColors.primaryColor
                                        : Colors.grey.shade300,
                                    width: 1.4,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.mail_outline_rounded,
                                  size: 19,
                                ),
                                label: Text(
                                  buttonLabel,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            if (requested) ...[
                              const SizedBox(height: 14),
                              Semantics(
                                liveRegion: true,
                                child: Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: AppColors.lightIceBlue,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: AppColors.primaryColor
                                          .withOpacity(0.25),
                                    ),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Icon(
                                        Icons.mark_email_read_rounded,
                                        color: AppColors.primaryColor,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          '$otpRequestMessage Isi soal keamanan yang baru sebelum mendaftar.',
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
                              ),
                              const SizedBox(height: 16),
                              _buildInputField(
                                label: 'Kode OTP',
                                hintText: 'Masukkan 6 digit OTP',
                                prefixIcon: Icons.pin_outlined,
                                controller: _c.registerOtpC,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                  LengthLimitingTextInputFormatter(6),
                                ],
                                autofillHints: const [
                                  AutofillHints.oneTimeCode,
                                ],
                              ),
                            ],
                            if (busy) ...[
                              const SizedBox(height: 12),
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
                          ],
                        );
                      }),

                      const SizedBox(height: 26),

                      // Tombol daftar
                      Container(
                            width: double.infinity,
                            height: 54,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  AppColors.primaryColor,
                                  Color.lerp(
                                    AppColors.primaryColor,
                                    Colors.black,
                                    0.22,
                                  )!,
                                ],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.primaryColor.withOpacity(
                                    0.35,
                                  ),
                                  blurRadius: 18,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: Material(
                              color: Colors.transparent,
                              child: Obx(() {
                                final ready =
                                    _c.registerOtpEmail.value.isNotEmpty &&
                                    !_c.isRegistrationBusy.value &&
                                    !_c.isLoadingCaptcha.value;
                                return ValueListenableBuilder<TextEditingValue>(
                                  valueListenable: _c.registerOtpC,
                                  builder: (context, value, _) {
                                    final enabled =
                                        ready && isValidOtp(value.text);
                                    return TextButton.icon(
                                      onPressed: enabled
                                          ? () {
                                              FocusScope.of(context).unfocus();
                                              _c.register(_agreeTerms);
                                            }
                                          : null,
                                      iconAlignment: IconAlignment.end,
                                      icon: const Icon(
                                        Icons.arrow_forward_rounded,
                                        size: 20,
                                      ),
                                      label: Text(
                                        'Daftar Sekarang',
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      style: TextButton.styleFrom(
                                        foregroundColor: Colors.white,
                                        disabledForegroundColor: Colors.white54,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                );
                              }),
                            ),
                          )
                          .animate()
                          .fadeIn(delay: 620.ms, duration: 500.ms)
                          .slideY(
                            begin: 0.15,
                            end: 0,
                            delay: 620.ms,
                            duration: 500.ms,
                            curve: Curves.easeOutCubic,
                          ),

                      const SizedBox(height: 24),

                      Row(
                        children: [
                          Expanded(child: Divider(color: Colors.grey[300])),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: Text(
                              'ATAU DAFTAR LEBIH CEPAT',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Colors.grey[400],
                                letterSpacing: 0.4,
                              ),
                            ),
                          ),
                          Expanded(child: Divider(color: Colors.grey[300])),
                        ],
                      ).animate().fadeIn(delay: 700.ms, duration: 500.ms),

                      const SizedBox(height: 24),

                      // Tombol Google
                      SizedBox(
                            width: double.infinity,
                            height: 54,
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                backgroundColor: Colors.white,
                                side: BorderSide(color: Colors.grey.shade300),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              onPressed: () => _c.signInWithGoogle(),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Image.asset(
                                    'assets/images/google.png',
                                    width: 22,
                                    height: 22,
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    'Daftar dengan Google',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.black87,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                          .animate()
                          .fadeIn(delay: 760.ms, duration: 500.ms)
                          .slideY(
                            begin: 0.1,
                            end: 0,
                            delay: 760.ms,
                            duration: 500.ms,
                            curve: Curves.easeOutCubic,
                          ),

                      const SizedBox(height: 24),

                      Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'Sudah punya akun?',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w400,
                                  color: Colors.grey[700],
                                ),
                              ),
                              const SizedBox(width: 4),
                              GestureDetector(
                                onTap: () => Get.back(),
                                child: Text(
                                  'Masuk',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primaryColor,
                                  ),
                                ),
                              ),
                            ],
                          )
                          .animate()
                          .fadeIn(delay: 840.ms, duration: 500.ms)
                          .slideY(
                            begin: 0.1,
                            end: 0,
                            delay: 840.ms,
                            duration: 500.ms,
                            curve: Curves.easeOutCubic,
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
    return Obx(() {
      final busy = _c.isRegistrationBusy.value;
      return PopScope(
        canPop: !busy,
        child: AbsorbPointer(absorbing: busy, child: page),
      );
    });
  }

  Widget _buildInputField({
    required String label,
    required String hintText,
    required IconData prefixIcon,
    required TextEditingController controller,
    TextInputType keyboardType = TextInputType.text,
    bool isPassword = false,
    ValueChanged<String>? onChanged,
    List<TextInputFormatter>? inputFormatters,
    Iterable<String>? autofillHints,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: Colors.grey[800],
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          onChanged: onChanged,
          inputFormatters: inputFormatters,
          autofillHints: autofillHints,
          obscureText: isPassword ? !_isPasswordVisible : false,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14.5,
            fontWeight: FontWeight.w500,
          ),
          cursorColor: AppColors.primaryColor,
          decoration: InputDecoration(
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
            suffixIcon: isPassword
                ? IconButton(
                    icon: Icon(
                      _isPasswordVisible
                          ? Icons.visibility_rounded
                          : Icons.visibility_off_rounded,
                      color: Colors.grey[500],
                      size: 20,
                    ),
                    onPressed: () {
                      setState(() {
                        _isPasswordVisible = !_isPasswordVisible;
                      });
                    },
                  )
                : null,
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
              borderSide: BorderSide(color: AppColors.primaryColor, width: 1.6),
            ),
          ),
        ),
      ],
    );
  }

}
