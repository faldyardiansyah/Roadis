import 'dart:convert';

final _otpPattern = RegExp(r'^[0-9]{6}$');

bool isValidOtp(String value) => _otpPattern.hasMatch(value);

String? newPasswordError(String value) {
  if (value.runes.length < 6) return 'Kata sandi minimal 6 karakter.';
  if (utf8.encode(value).length > 72) return 'Kata sandi terlalu panjang.';
  return null;
}
