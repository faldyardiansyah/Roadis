import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:http/http.dart' as http;
import 'package:roadis/auth/services/session_storage.dart';
import 'package:roadis/core/api_config.dart';

import '../models/detection_result.dart';

class GroqAnalysisException implements Exception {
  const GroqAnalysisException(this.message);

  final String message;

  @override
  String toString() => message;
}

class GroqService {
  static const int _maxPhotoBytes = 5 * 1024 * 1024;

  static Future<DetectionResult> detectRoadDamage(
    Uint8List photo, {
    required String filename,
    http.Client? client,
  }) async {
    final token = SessionStorage.getToken()?.trim();
    if (token == null || token.isEmpty) {
      throw const GroqAnalysisException(
        'Silakan login untuk menganalisis foto.',
      );
    }
    if (photo.isEmpty || photo.length > _maxPhotoBytes) {
      throw const GroqAnalysisException(
        'Gunakan foto berukuran maksimal 5 MiB.',
      );
    }

    final httpClient = client ?? http.Client();
    final abort = Completer<void>();
    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}/warga/ai/analyze');
      if (!uri.hasAuthority || !const {'http', 'https'}.contains(uri.scheme)) {
        throw const GroqAnalysisException(
          'Alamat layanan analisis foto tidak valid.',
        );
      }
      if (kReleaseMode && uri.scheme != 'https') {
        throw const GroqAnalysisException(
          'Analisis foto memerlukan koneksi HTTPS.',
        );
      }
      final request =
          http.AbortableMultipartRequest(
              'POST',
              uri,
              abortTrigger: abort.future,
            )
            ..followRedirects = false
            ..headers.addAll({
              'Accept': 'application/json',
              'Authorization': 'Bearer $token',
            })
            ..files.add(
              http.MultipartFile.fromBytes('foto', photo, filename: filename),
            );

      final response = await httpClient
          .send(request)
          .then(http.Response.fromStream)
          .timeout(
            const Duration(seconds: 40),
            onTimeout: () {
              abort.complete();
              throw const GroqAnalysisException('Analisis foto terlalu lama.');
            },
          );
      if (response.statusCode != 200) {
        throw GroqAnalysisException(switch (response.statusCode) {
          401 || 403 => 'Sesi tidak dapat digunakan untuk menganalisis foto.',
          400 || 413 || 415 =>
            'Foto tidak dapat dianalisis. Gunakan JPEG atau PNG hingga 5 MiB.',
          429 => 'Layanan analisis foto sedang sibuk. Coba lagi sebentar.',
          504 => 'Analisis foto terlalu lama.',
          _ => 'Layanan analisis foto belum dapat digunakan.',
        });
      }

      final body = jsonDecode(utf8.decode(response.bodyBytes));
      if (body is! Map<String, dynamic> || body['status'] != 'success') {
        throw const FormatException();
      }
      final data = body['data'];
      if (data is! Map<String, dynamic>) throw const FormatException();

      final isRoad = data['is_road'];
      final className = data['damage_type'];
      final severity = data['severity'];
      final confidence = data['confidence'];
      final description = data['description'];
      final aiModel = data['ai_model'];
      if (isRoad is! bool ||
          className is! String ||
          severity is! String ||
          !const {
            'ringan',
            'sedang',
            'berat',
            'belum_dinilai',
          }.contains(severity) ||
          confidence is! num ||
          !confidence.isFinite ||
          confidence < 0 ||
          confidence > 1 ||
          description is! String ||
          description.trim().isEmpty ||
          description.runes.length > 2048 ||
          aiModel is! String ||
          !aiModel.trim().startsWith('groq_') ||
          aiModel.trim().runes.length > 100) {
        throw const FormatException();
      }

      final classId = kYoloClassNames.indexOf(className);
      if (className == 'none') {
        if (severity != 'belum_dinilai' || confidence != 0) {
          throw const FormatException();
        }
      } else if (!isRoad || classId == -1) {
        throw const FormatException();
      }

      return DetectionResult(
        classId: classId,
        className: className,
        displayName: isRoad
            ? kClassDisplayNames[className] ?? 'Tidak ada kerusakan terdeteksi'
            : 'Bukan Foto Jalan',
        confidence: confidence.toDouble(),
        x1: 0,
        y1: 0,
        x2: 0,
        y2: 0,
        severityEstimate: severity == 'belum_dinilai' ? null : severity,
        isRoad: isRoad,
        aiModel: aiModel.trim(),
        description: description,
      );
    } on http.ClientException {
      throw const GroqAnalysisException('Koneksi untuk analisis foto gagal.');
    } on FormatException {
      throw const GroqAnalysisException('Respons analisis foto tidak valid.');
    } finally {
      if (client == null) httpClient.close();
    }
  }
}
