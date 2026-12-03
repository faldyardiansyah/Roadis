import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:roadis/core/api_config.dart';
import 'package:roadis/auth/services/session_storage.dart';

import '../models/chat_message_model.dart';

class ChatException implements Exception {
  final String message;
  final int? statusCode;

  ChatException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class ChatService {
  static const int maxImageBytes = 5 * 1024 * 1024;
  static const _imageTypes = {'image/jpeg', 'image/png', 'image/webp'};

  Map<String, String> _headers() {
    final token = SessionStorage.getToken();

    return {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? data,
  }) async {
    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}$path');
      final headers = _headers();

      late http.Response response;

      if (method == 'GET') {
        response = await http
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 15));
      } else if (method == 'POST') {
        response = await http
            .post(uri, headers: headers, body: jsonEncode(data ?? {}))
            .timeout(const Duration(seconds: 15));
      } else if (method == 'PUT') {
        response = await http
            .put(uri, headers: headers, body: jsonEncode(data ?? {}))
            .timeout(const Duration(seconds: 15));
      } else {
        throw ChatException('Metode request tidak didukung');
      }

      final decoded = response.body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(response.body);

      if (decoded is! Map<String, dynamic>) {
        throw ChatException('Format respons server tidak sesuai');
      }

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return decoded;
      }

      throw ChatException(
        decoded['error']?.toString() ??
            decoded['message']?.toString() ??
            'Gagal mengakses chat (${response.statusCode})',
      );
    } on SocketException {
      throw ChatException('Tidak bisa terhubung ke server');
    } on http.ClientException {
      throw ChatException('Tidak bisa terhubung ke server');
    } on TimeoutException {
      throw ChatException('Koneksi timeout, coba lagi');
    } on FormatException {
      throw ChatException('Respons server bukan JSON yang valid');
    }
  }

  List<ChatMessageModel> _parseMessages(Map<String, dynamic> body) {
    final timeline = body['messages'];
    final data = timeline ?? body['data'];

    if (data == null) return [];

    if (data is! List) {
      throw ChatException('Data chat dari server tidak berbentuk list');
    }

    return data
        .map(
          (item) => timeline != null
              ? ChatMessageModel.fromTimeline(
                  Map<String, dynamic>.from(item as Map),
                )
              : ChatMessageModel.fromJson(
                  Map<String, dynamic>.from(item as Map),
                ),
        )
        .toList();
  }

  // Warga: melihat chat pada laporan tertentu.
  Future<List<ChatMessageModel>> getChatWarga(int laporanId) async {
    final body = await _request('GET', '/warga/laporan/$laporanId/chat');

    return _parseMessages(body);
  }

  // Warga: mengirim pesan pada laporan tertentu.
  Future<void> kirimPesanWarga({
    required int laporanId,
    required String pesan,
    Uint8List? image,
  }) async {
    final path = '/warga/laporan/$laporanId/chat';
    if (image != null) {
      if (image.isEmpty || image.length > maxImageBytes) {
        throw ChatException('Ukuran gambar maksimal 5 MB');
      }
      final request =
          http.MultipartRequest('POST', Uri.parse('${ApiConfig.baseUrl}$path'))
            ..headers.addAll(_headers()..remove('Content-Type'))
            ..fields['pesan'] = pesan
            ..files.add(
              http.MultipartFile.fromBytes(
                'lampiran',
                image,
                filename: 'gambar',
              ),
            );
      final response = await _privateRequest(request, maxBytes: 64 * 1024);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ChatException(switch (response.statusCode) {
          401 => 'Sesi berakhir. Silakan masuk kembali.',
          403 => 'Anda tidak memiliki akses ke chat ini.',
          413 => 'Ukuran gambar maksimal 5 MB.',
          415 => 'Gunakan gambar JPEG, PNG, atau WebP.',
          _ => 'Gagal mengirim gambar chat. Coba lagi.',
        });
      }
      return;
    }
    await _request('POST', path, data: {'pesan': pesan});
  }

  Future<Uint8List> getCitizenAttachment(int chatId) async {
    if (chatId <= 0) throw ChatException('Lampiran tidak valid');
    final request =
        http.Request(
            'GET',
            Uri.parse('${ApiConfig.baseUrl}/chat/attachments/$chatId'),
          )
          ..headers.addAll(_headers()..remove('Content-Type'))
          ..headers['Accept'] = _imageTypes.join(', ');
    final response = await _privateRequest(request, maxBytes: maxImageBytes);
    if (response.statusCode != 200) {
      final message = switch (response.statusCode) {
        401 => 'Sesi berakhir. Silakan masuk kembali.',
        403 => 'Anda tidak memiliki akses ke gambar ini.',
        404 => 'Lampiran chat tidak ditemukan.',
        504 => 'Waktu mengambil gambar habis.',
        _ => 'Gambar chat tidak dapat dimuat.',
      };
      throw ChatException(message, statusCode: response.statusCode);
    }
    if (!_imageTypes.contains(response.headers['content-type']) ||
        response.bodyBytes.isEmpty) {
      throw ChatException('Gambar chat tidak dapat dimuat');
    }
    return response.bodyBytes;
  }

  Future<http.Response> _privateRequest(
    http.BaseRequest request, {
    required int maxBytes,
  }) async {
    final client = http.Client();
    request.followRedirects = false;
    try {
      return await client
          .send(request)
          .then((response) async {
            final content = BytesBuilder(copy: false);
            await for (final chunk in response.stream) {
              if (content.length + chunk.length > maxBytes) {
                throw ChatException('Ukuran respons lampiran melebihi batas');
              }
              content.add(chunk);
            }
            return http.Response.bytes(
              content.takeBytes(),
              response.statusCode,
              headers: response.headers,
            );
          })
          .timeout(const Duration(seconds: 25));
    } on SocketException {
      throw ChatException('Tidak bisa terhubung ke server');
    } on http.ClientException {
      throw ChatException('Tidak bisa terhubung ke server');
    } on TimeoutException {
      throw ChatException('Koneksi timeout, coba lagi');
    } finally {
      client.close();
    }
  }

  // Admin: melihat chat pada laporan tertentu.
  Future<List<ChatMessageModel>> getChatAdmin(int laporanId) async {
    final body = await _request('GET', '/admin/laporan/$laporanId/chat');

    return _parseMessages(body);
  }

  // Admin: membalas pesan berdasarkan ID chat.
  Future<void> balasPesanAdmin({
    required int chatId,
    required String balasan,
  }) async {
    await _request('PUT', '/admin/chat/$chatId', data: {'balasan': balasan});
  }
}
