import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:roadis/auth/auth_validation.dart';
import 'package:roadis/auth/services/auth_service.dart';
import 'package:roadis/utils/app_colors.dart';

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

  String? _requestedEmail;
  String? _error;
  bool _busy = false;
  bool _obscurePassword = true;

  void _changeEmail(String value) {
    if (value.trim().toLowerCase() == _requestedEmail) return;
    setState(() {
      _requestedEmail = null;
      _otp.clear();
      _error = null;
    });
  }

  Future<void> _sendOtp() async {
    if (_busy) return;
    final email = _email.text.trim();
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
      setState(() {
        _requestedEmail = email.toLowerCase();
        _otp.clear();
      });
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
    _email.dispose();
    _otp.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final requested = _requestedEmail != null;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Atur Ulang Kata Sandi'),
        foregroundColor: Colors.white,
        backgroundColor: AppColors.primaryColor,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(24),
              children: [
                const Text(
                  'Minta kode OTP melalui email untuk membuat kata sandi baru.',
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _email,
                  enabled: !_busy,
                  onChanged: _changeEmail,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  decoration: const InputDecoration(
                    labelText: 'Alamat Email',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _sendOtp,
                  icon: const Icon(Icons.mail_outline_rounded),
                  label: Text(
                    requested ? 'Kirim Ulang OTP' : 'Kirim OTP ke Email',
                  ),
                ),
                if (requested) ...[
                  const SizedBox(height: 8),
                  Semantics(
                    liveRegion: true,
                    child: const Text(otpRequestMessage),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _otp,
                    enabled: !_busy,
                    keyboardType: TextInputType.number,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Kode OTP',
                      hintText: 'Masukkan 6 digit OTP',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _password,
                    enabled: !_busy,
                    obscureText: _obscurePassword,
                    autofillHints: const [AutofillHints.newPassword],
                    decoration: InputDecoration(
                      labelText: 'Kata Sandi Baru',
                      helperText: 'Minimal 6 karakter',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        tooltip: _obscurePassword
                            ? 'Tampilkan kata sandi'
                            : 'Sembunyikan kata sandi',
                        onPressed: _busy
                            ? null
                            : () => setState(
                                () => _obscurePassword = !_obscurePassword,
                              ),
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility
                              : Icons.visibility_off,
                        ),
                      ),
                    ),
                  ),
                ],
                if (_error case final error?) ...[
                  const SizedBox(height: 12),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      error,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ],
                if (_busy) ...[
                  const SizedBox(height: 16),
                  const LinearProgressIndicator(
                    semanticsLabel: 'Memproses permintaan OTP',
                  ),
                ],
                const SizedBox(height: 12),
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _otp,
                  builder: (context, value, _) => FilledButton(
                    onPressed: !_busy && requested && isValidOtp(value.text)
                        ? _resetPassword
                        : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primaryColor,
                    ),
                    child: const Text('Simpan Kata Sandi Baru'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
