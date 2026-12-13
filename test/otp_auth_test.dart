import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:roadis/auth/auth_validation.dart';
import 'package:roadis/auth/screens/forgot_password_screen.dart';
import 'package:roadis/auth/services/auth_service.dart';

const _email = 'warga@example.invalid';
const _otp = '012345';

void main() {
  test('sends the verified OTP and registration DTOs', () async {
    final calls = <List<Object?>>[];
    await http.runWithClient(
      () async {
        final service = AuthService();
        await service.sendRegisterOtp(
          email: _email,
          captchaId: 'send-challenge',
          captchaAnswer: '4',
        );
        final result = await service.register(
          name: 'Warga Uji',
          email: _email,
          password: 'sandi-uji',
          otp: _otp,
          captchaId: 'register-challenge',
          captchaAnswer: '8',
        );
        expect(result, isNull);
        await service.forgotPassword(email: _email);
        await service.resetPassword(
          email: _email,
          otp: _otp,
          newPassword: 'sandi-baru',
        );
      },
      () => MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.headers['Authorization'], isNull);
        calls.add([request.url.path, jsonDecode(request.body)]);
        return http.Response(
          '{"status":"success"}',
          request.url.path.endsWith('/register') ? 201 : 200,
        );
      }),
    );

    expect(calls, [
      [
        '/api/register/send-otp',
        {
          'email': _email,
          'captcha_id': 'send-challenge',
          'captcha_answer': '4',
        },
      ],
      [
        '/api/register',
        {
          'name': 'Warga Uji',
          'email': _email,
          'password': 'sandi-uji',
          'otp': _otp,
          'captcha_id': 'register-challenge',
          'captcha_answer': '8',
        },
      ],
      [
        '/api/forgot-password',
        {'email': _email},
      ],
      [
        '/api/reset-password',
        {'email': _email, 'otp': _otp, 'new_password': 'sandi-baru'},
      ],
    ]);
  });

  test('does not show account lookup details and handles OTP limits', () async {
    for (final (status, response, message) in [
      (404, '{"message":"Email tidak terdaftar"}', 'Permintaan kode OTP gagal'),
      (429, '<html>Rate limit</html>', 'Terlalu banyak permintaan OTP'),
    ]) {
      await expectLater(
        http.runWithClient(
          () => AuthService().forgotPassword(email: _email),
          () => MockClient((_) async => http.Response(response, status)),
        ),
        throwsA(
          isA<AuthException>().having(
            (error) => error.message,
            'message',
            startsWith(message),
          ),
        ),
      );
    }
    for (final (status, message) in [
      (400, 'Kode OTP salah, kedaluwarsa, atau sudah digunakan'),
      (429, 'Terlalu banyak percobaan OTP'),
    ]) {
      await expectLater(
        http.runWithClient(
          () => AuthService().resetPassword(
            email: _email,
            otp: _otp,
            newPassword: 'sandi-baru',
          ),
          () => MockClient(
            (_) async => http.Response('{"status":"error"}', status),
          ),
        ),
        throwsA(
          isA<AuthException>().having(
            (error) => error.message,
            'message',
            startsWith(message),
          ),
        ),
      );
    }
  });

  test('requires exactly six ASCII digits, including leading zero', () {
    expect(isValidOtp(_otp), isTrue);
    for (final invalid in [
      '',
      '12345',
      '1234567',
      '12345a',
      '１２３４５６',
      '123456\n',
    ]) {
      expect(isValidOtp(invalid), isFalse);
    }
  });

  testWidgets('only enables reset for a complete OTP for the current email', (
    tester,
  ) async {
    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          const MaterialApp(home: ForgotPasswordScreen(initialEmail: _email)),
        );
        final submit = find.widgetWithText(
          ElevatedButton,
          'Simpan Kata Sandi Baru',
        );
        expect(tester.widget<ElevatedButton>(submit).onPressed, isNull);
        await tester.tap(find.text('Kirim OTP ke Email'));
        await tester.pumpAndSettle();
        expect(find.text(otpRequestMessage), findsOneWidget);

        final code = find.byWidgetPredicate(
          (widget) =>
              widget is TextField &&
              widget.keyboardType == TextInputType.number,
        );
        await tester.enterText(code, '01234');
        await tester.pump();
        await tester.ensureVisible(submit);
        expect(tester.widget<ElevatedButton>(submit).onPressed, isNull);
        await tester.enterText(code, _otp);
        await tester.pump();
        expect(tester.widget<ElevatedButton>(submit).onPressed, isNotNull);

        final address = find.byWidgetPredicate(
          (widget) =>
              widget is TextField &&
              widget.keyboardType == TextInputType.emailAddress,
        );
        await tester.enterText(address, 'other@example.invalid');
        await tester.pumpAndSettle();
        expect(tester.widget<ElevatedButton>(submit).onPressed, isNull);
        expect(find.text(otpRequestMessage), findsNothing);
      },
      () => MockClient((request) async {
        expect(request.url.path, '/api/forgot-password');
        expect(jsonDecode(request.body), {'email': _email});
        return http.Response('{"status":"success"}', 200);
      }),
    );
  });
}
