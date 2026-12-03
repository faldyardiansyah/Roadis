import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:roadis/core/api_config.dart';
import 'package:roadis/modules/chat/models/chat_message_model.dart';
import 'package:roadis/modules/chat/services/chat_service.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const session = 'synthetic-chat-jwt';
  late Directory storage;
  setUpAll(() async {
    storage = await Directory.systemTemp.createTemp('roadis-chat-test-');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async {
        if (call.method == 'getApplicationDocumentsDirectory') {
          return storage.path;
        }
        throw MissingPluginException(call.method);
      },
    );
    await GetStorage.init();
    await GetStorage().write('token', session);
  });
  tearDownAll(() async {
    if (!Platform.isWindows) await storage.delete(recursive: true);
  });

  final image = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]);

  test('timeline accepts a matching private image only on a citizen event', () {
    final event = {
      'chat_id': 9,
      'sender_type': 'warga',
      'text': '',
      'citizen_attachment': {'path': '/chat/attachments/9'},
    };
    final item = ChatMessageModel.fromTimeline(event);
    expect(item.pesan, isEmpty);
    expect(item.hasCitizenAttachment, isTrue);
    expect(item.lampiranBalasanUrl, isNull);
    expect(
      ChatMessageModel.fromTimeline({...event, 'sender_type': 'admin'})
          .hasCitizenAttachment,
      isFalse,
    );
    expect(
      ChatMessageModel.fromTimeline({...event, 'chat_id': 10})
          .hasCitizenAttachment,
      isFalse,
    );
    expect(
      ChatMessageModel.fromTimeline({
        ...event,
        'citizen_attachment': {
          'path': 'https://example.invalid/chat/attachments/9',
        },
      }).hasCitizenAttachment,
      isFalse,
    );
  });

  for (final text in ['', 'Foto sintetis']) {
    test('sends one multipart image with text length ${text.length}', () async {
      await http.runWithClient(
        () => ChatService().kirimPesanWarga(
          laporanId: 41,
          pesan: text,
          image: image,
        ),
        () => MockClient((request) async {
          expect(request.method, 'POST');
          expect(
            request.url,
            Uri.parse('${ApiConfig.baseUrl}/warga/laporan/41/chat'),
          );
          expect(request.followRedirects, isFalse);
          expect(request.headers['authorization'], 'Bearer $session');
          expect(
            request.headers['content-type'],
            startsWith('multipart/form-data; boundary='),
          );
          final body = latin1.decode(request.bodyBytes);
          final textPart = body
              .split(RegExp(r'--dart-http-boundary-[^\r\n]+'))
              .singleWhere((part) => part.contains('name="pesan"'));
          expect(textPart.split('\r\n\r\n').last, '$text\r\n');
          expect('name="lampiran"'.allMatches(body), hasLength(1));
          expect(body, contains(latin1.decode(image)));
          return http.Response('{}', 200);
        }),
      );
    });
  }

  test(
    'retrieves the image from the ROADIS API with redirects disabled',
    () async {
      final data = await http.runWithClient(
        () => ChatService().getCitizenAttachment(9),
        () => MockClient((request) async {
          expect(
            request.url,
            Uri.parse('${ApiConfig.baseUrl}/chat/attachments/9'),
          );
          expect(request.followRedirects, isFalse);
          expect(request.headers['authorization'], 'Bearer $session');
          return http.Response.bytes(
            image,
            200,
            headers: {'content-type': 'image/png'},
          );
        }),
      );
      expect(data, image);
    },
  );

  test('provides a safe message for a rejected upload', () async {
    await expectLater(
      http.runWithClient(
        () => ChatService().kirimPesanWarga(
          laporanId: 41,
          pesan: '',
          image: image,
        ),
        () => MockClient(
          (_) async => http.Response('<html>private diagnostic</html>', 415),
        ),
      ),
      throwsA(
        isA<ChatException>().having(
          (error) => error.message,
          'message',
          'Gunakan gambar JPEG, PNG, atau WebP.',
        ),
      ),
    );
  });

  for (final (status, message) in [
    (404, 'Lampiran chat tidak ditemukan.'),
    (502, 'Gambar chat tidak dapat dimuat.'),
    (504, 'Waktu mengambil gambar habis.'),
  ]) {
    test('reports image fetch failure for HTTP $status', () async {
      await expectLater(
        http.runWithClient(
          () => ChatService().getCitizenAttachment(9),
          () => MockClient(
            (_) async => http.Response('synthetic detail', status),
          ),
        ),
        throwsA(
          isA<ChatException>()
              .having((error) => error.statusCode, 'statusCode', status)
              .having((error) => error.message, 'message', message),
        ),
      );
    });
  }
}
