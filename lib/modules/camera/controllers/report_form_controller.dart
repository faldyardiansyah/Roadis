import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geocoding/geocoding.dart' as geo;
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:roadis/auth/services/session_storage.dart';
import 'package:roadis/core/api_config.dart';
import 'package:roadis/core/backend_http.dart';
import 'package:roadis/core/detection/models/report_photo_analysis.dart';
import 'package:roadis/core/laporan/models/wilayah_model.dart';

class ReportFormController extends GetxController {
  late ReportPhotoAnalysis _photoAnalysis;
  ReportPhotoAnalysis get photoAnalysis => _photoAnalysis;
  Uint8List? Function()? _getFallbackPhotoBytes;
  String? _suggestedType;
  String _suggestedTitle = '';
  String _suggestedDescription = '';
  List<WilayahModel> wilayahList = [];

  late final TextEditingController judulController;
  late final TextEditingController deskripsiController;

  late final LatLng? gpsPoint;
  final pickedPoint = Rxn<LatLng>();
  final MapController mapController = MapController();
  final Distance distance = const Distance();

  final DateTime waktu = DateTime.now();

  final isSubmitting = false.obs;
  final isCheckingRoad = false.obs;

  final selectedType = Rxn<String>();
  final selectedWilayahId = Rxn<int>();

  final roadDetected = Rxn<bool>();
  final jarakJalanOSM = Rxn<double>();
  final namaJalanOSM = Rxn<String>();
  final jenisJalanOSM = Rxn<String>();
  final kewenanganOSM = Rxn<String>();
  final penjelasanKewenangan = Rxn<String>();
  final roadCheckError = Rxn<String>();
  int _roadCheckSeq = 0;
  bool _wilayahSelectedManually = false;

  final List<String> jenisKerusakan = [
    'Retak Buaya',
    'Retak Tepi',
    'Retak Memanjang',
    'Tambalan',
    'Lubang Jalan',
    'Jalan Bergelombang',
    'Retak Melintang',
  ];

  static const double maxShiftMeters = 1000;

  bool get isGoodTime => waktu.hour >= 6 && waktu.hour < 15;

  bool get isEvening => waktu.hour >= 15 && waktu.hour < 18;

  String _two(int n) => n.toString().padLeft(2, '0');

  String get jamText => '${_two(waktu.hour)}:${_two(waktu.minute)}';

  String get tanggalText =>
      '${_two(waktu.day)}/${_two(waktu.month)}/${waktu.year}';

  void initialize({
    required ReportPhotoAnalysis photoAnalysis,
    required Position? position,
    required List<WilayahModel> wilayahList,
    Uint8List? Function()? getFallbackPhotoBytes,
  }) {
    this.wilayahList = wilayahList;
    _getFallbackPhotoBytes = getFallbackPhotoBytes;

    final gps = position == null
        ? null
        : LatLng(position.latitude, position.longitude);
    gpsPoint = gps != null && _isValidPoint(gps) ? gps : null;
    setPhotoAnalysis(photoAnalysis);

    final initialPoint = gpsPoint;
    if (initialPoint != null) _selectPoint(initialPoint);
  }

  @override
  void onInit() {
    super.onInit();
    judulController = TextEditingController();
    deskripsiController = TextEditingController();
  }

  @override
  void onClose() {
    judulController.dispose();
    deskripsiController.dispose();
    super.onClose();
  }

  String _norm(String s) => s
      .toLowerCase()
      .replaceAll(
        RegExp(r'kabupaten|kab\.|kota|kecamatan|kec\.|kelurahan|desa'),
        '',
      )
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  void setPhotoAnalysis(ReportPhotoAnalysis analysis) {
    _photoAnalysis = analysis;
    final detection = analysis.primary;
    final suggestedType =
        detection != null &&
            detection.hasDamage &&
            detection.confidence >= 0.8 &&
            detection.confidence <= 1
        ? detection.displayName
        : null;
    final suggestedTitle = suggestedType == null
        ? ''
        : 'Laporan Kerusakan $suggestedType';
    final suggestedDescription = suggestedType == null
        ? ''
        : 'Ditemukan kondisi kerusakan jalan berupa $suggestedType dengan '
              'tingkat keyakinan AI ${(detection!.confidence * 100).toStringAsFixed(1)}%. '
              'Mohon tindak lanjut dari pihak terkait.';

    if (selectedType.value == _suggestedType) {
      selectedType.value = suggestedType;
    }
    if (judulController.text == _suggestedTitle) {
      judulController.text = suggestedTitle;
    }
    if (deskripsiController.text == _suggestedDescription) {
      deskripsiController.text = suggestedDescription;
    }
    _suggestedType = suggestedType;
    _suggestedTitle = suggestedTitle;
    _suggestedDescription = suggestedDescription;
  }

  Future<void> detectWilayah(LatLng point) async {
    if (wilayahList.isEmpty || _wilayahSelectedManually) return;

    try {
      final marks = await geo.placemarkFromCoordinates(
        point.latitude,
        point.longitude,
      );

      if (isClosed ||
          marks.isEmpty ||
          _wilayahSelectedManually ||
          pickedPoint.value != point) {
        return;
      }

      final m = marks.first;
      final candidates = [
        m.subLocality,
        m.locality,
        m.subAdministrativeArea,
        m.administrativeArea,
      ].whereType<String>().map(_norm).where((e) => e.isNotEmpty).toList();

      for (final w in wilayahList) {
        final name = _norm(w.nama);
        if (name.isEmpty) continue;

        if (candidates.any((c) => c.contains(name) || name.contains(c))) {
          selectedWilayahId.value = w.id;
          return;
        }
      }
    } catch (_) {
      // Wilayah masih dapat dipilih secara manual.
    }
  }

  void selectWilayah(int? id) {
    _wilayahSelectedManually = id != null;
    selectedWilayahId.value = id;
  }

  static bool _isValidPoint(LatLng point) =>
      point.latitude.isFinite &&
      point.longitude.isFinite &&
      point.latitude.abs() <= 90 &&
      point.longitude.abs() <= 180;

  LatLng clampToZone(LatLng point) {
    final gps = gpsPoint;
    if (gps == null) return point;
    final d = distance.distance(gps, point);
    if (d <= maxShiftMeters) return point;

    final bearing = distance.bearing(gps, point);
    return distance.offset(gps, maxShiftMeters, bearing);
  }

  void onMapTap(LatLng point) {
    if (_isValidPoint(point)) _selectPoint(clampToZone(point));
  }

  void _selectPoint(LatLng point) {
    pickedPoint.value = point;
    detectWilayah(point);
    checkRoad(point);
  }

  void resetPoint() {
    final gps = gpsPoint;
    if (gps == null) return;
    mapController.move(gps, 20);
    _selectPoint(gps);
  }

  Future<void> checkRoad(LatLng point) async {
    final seq = ++_roadCheckSeq;

    isCheckingRoad.value = true;
    roadCheckError.value = null;

    roadDetected.value = null;
    namaJalanOSM.value = null;
    jenisJalanOSM.value = null;
    jarakJalanOSM.value = null;
    kewenanganOSM.value = null;
    penjelasanKewenangan.value = null;

    try {
      final token = SessionStorage.getToken()?.trim();

      final uri = Uri.parse('${ApiConfig.baseUrl}/warga/cek-jalan').replace(
        queryParameters: {
          'latitude': point.latitude.toString(),
          'longitude': point.longitude.toString(),
        },
      );

      final headers = <String, String>{'Accept': 'application/json'};

      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }

      final response = await requestBackend('GET', uri, headers: headers)
          .timeout(const Duration(seconds: 30));

      if (seq != _roadCheckSeq) return;

      dynamic body;

      try {
        body = jsonDecode(response.body);
      } catch (_) {
        throw Exception(
          'Respons server bukan JSON (HTTP ${response.statusCode}).',
        );
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = body is Map ? body['message']?.toString() : null;
        throw Exception(message ?? 'HTTP ${response.statusCode}');
      }

      if (body is! Map || body['data'] is! Map) {
        throw Exception('Format respons API tidak sesuai.');
      }

      final data = Map<String, dynamic>.from(body['data'] as Map);
      final detected = data['terdeteksi'] == true;

      roadDetected.value = detected;
      penjelasanKewenangan.value = data['keterangan']?.toString();

      if (!detected) {
        roadCheckError.value = null;
        penjelasanKewenangan.value =
            'Jalan tidak ditemukan di sekitar titik GPS. '
            'Coba pilih titik yang lebih dekat ke badan jalan.';
        return;
      }

      namaJalanOSM.value = data['nama_jalan']?.toString();
      jenisJalanOSM.value = data['jenis_jalan']?.toString() ?? 'belum_pasti';

      final jarak = data['jarak_meter'];

      jarakJalanOSM.value = jarak is num
          ? jarak.toDouble()
          : double.tryParse(jarak?.toString() ?? '');

      final highway = (jenisJalanOSM.value ?? '').trim().toLowerCase();

      switch (highway) {
        case 'motorway':
        case 'motorway_link':
        case 'trunk':
        case 'trunk_link':
        case 'nasional':
          kewenanganOSM.value = 'Pemerintah Pusat (Nasional RI / PUPR)';
          penjelasanKewenangan.value = 'Ruas jalan nasional kewenangan Pemerintah Pusat / Kementerian PUPR RI. Di tingkat lokal, laporan tetap dimonitor dan diteruskan oleh Dinas PU Kab. Indramayu.';
          break;

        case 'primary':
        case 'primary_link':
        case 'provinsi':
          kewenanganOSM.value = 'Pemerintah Provinsi (Jawa Barat)';
          penjelasanKewenangan.value = 'Ruas jalan provinsi kewenangan Dinas Bina Marga Provinsi Jawa Barat. Di tingkat lokal, laporan tetap dimonitor dan dikoordinasikan oleh Dinas PU Kab. Indramayu.';
          break;

        case 'secondary':
        case 'secondary_link':
        case 'tertiary':
        case 'tertiary_link':
        case 'kabupaten':
          kewenanganOSM.value = 'Pemerintah Kabupaten (Kab. Indramayu)';
          penjelasanKewenangan.value = 'Ruas jalan kabupaten di bawah kewenangan teknis Dinas Pekerjaan Umum (DPUPR) Kabupaten Indramayu.';
          break;

        case 'residential':
        case 'living_street':
        case 'unclassified':
        case 'service':
        case 'road':
        case 'track':
        case 'path':
        case 'desa':
          kewenanganOSM.value = 'Pemerintah Desa (Pemdes)';
          penjelasanKewenangan.value = 'Ruas jalan lingkungan/permukiman desa di bawah kewenangan Pemerintah Desa setempat.';
          break;

        default:
          kewenanganOSM.value = 'Belum dapat dipastikan';
          penjelasanKewenangan.value = 'Tipe jalan berhasil ditemukan dari OpenStreetMap, instansi penanggung jawab resmi akan diverifikasi oleh admin.';
      }
    } on TimeoutException {
      if (seq != _roadCheckSeq) return;

      roadDetected.value = null;
      roadCheckError.value = 'Server terlalu lama merespons. Silakan periksa ulang beberapa saat lagi.';
    } on SocketException {
      if (seq != _roadCheckSeq) return;

      roadDetected.value = null;
      roadCheckError.value =
          'Tidak dapat terhubung ke server. Periksa koneksi jaringan Anda.';
    } catch (e) {
      if (seq != _roadCheckSeq) return;

      roadDetected.value = null;
      roadCheckError.value = e.toString().replaceFirst('Exception: ', '');
    } finally {
      if (seq == _roadCheckSeq) {
        isCheckingRoad.value = false;
      }
    }
  }

  Future<Map<String, dynamic>?> submitReport() async {
    if (isSubmitting.value) return null;

    final point = pickedPoint.value;
    if (point == null || !_isValidPoint(point)) {
      throw Exception('Ketuk peta untuk memilih titik laporan.');
    }

    final token = SessionStorage.getToken()?.trim();

    if (token == null || token.isEmpty) {
      throw Exception('Sesi login kamu sudah berakhir. Silakan login kembali.');
    }

    final wilayahId = selectedWilayahId.value;

    if (wilayahId == null) {
      throw Exception('Silakan pilih wilayah tempat kerusakan ditemukan.');
    }

    final judul = judulController.text.trim();
    final deskripsi = deskripsiController.text.trim();
    final tipe = selectedType.value?.trim();

    if (judul.isEmpty) {
      throw Exception('Judul laporan belum diisi.');
    }

    if (deskripsi.isEmpty) {
      throw Exception('Deskripsi laporan belum diisi.');
    }

    if (tipe == null || tipe.isEmpty) {
      throw Exception('Silakan pilih jenis kerusakan jalan.');
    }

    isSubmitting.value = true;

    try {
      final analysis = photoAnalysis;
      final image = analysis.image;
      final imageFile = File(image.path);
      final fallbackBytes = _getFallbackPhotoBytes?.call();
      final hasFile = imageFile.existsSync() && await imageFile.length() > 0;
      if (!hasFile && (fallbackBytes == null || fallbackBytes.isEmpty)) {
        throw Exception('Foto laporan kosong atau tidak ditemukan. Silakan ambil foto kembali.');
      }
      final uri = Uri.parse('${ApiConfig.baseUrl}/warga/laporan');

      final abort = Completer<void>();
      final request = http.AbortableMultipartRequest(
        'POST',
        uri,
        abortTrigger: abort.future,
      )..followRedirects = false;

      request.headers.addAll({
        'Accept': 'application/json',
        'Authorization': 'Bearer $token',
      });

      request.fields.addAll({
        'judul': judul,
        'deskripsi': deskripsi,
        'tipe_kerusakan': tipe,
        'wilayah_id': wilayahId.toString(),
        'latitude': point.latitude.toString(),
        'longitude': point.longitude.toString(),
        ...analysis.multipartFields(),
      });

      if (hasFile) {
        request.files.add(await http.MultipartFile.fromPath('foto', image.path));
      } else {
        request.files.add(
          http.MultipartFile.fromBytes(
            'foto',
            fallbackBytes!,
            filename: image.name.isNotEmpty ? image.name : 'laporan.jpg',
          ),
        );
      }

      final response = await request
          .send()
          .then(http.Response.fromStream)
          .timeout(
            const Duration(seconds: 60),
            onTimeout: () {
              abort.complete();
              throw TimeoutException('upload foto');
            },
          );

      dynamic body;

      try {
        body = jsonDecode(response.body);
      } catch (_) {
        throw Exception(
          'Server memberikan respons yang belum bisa dibaca. '
          'Silakan coba beberapa saat lagi.',
        );
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = body is Map ? body['message']?.toString() : null;

        throw Exception(
          message ?? 'Laporan belum berhasil dikirim. Silakan coba lagi.',
        );
      }

      if (body is! Map || body['status'] != 'success') {
        final message = body is Map ? body['message']?.toString() : null;

        throw Exception(
          message ?? 'Laporan belum dikonfirmasi berhasil oleh server.',
        );
      }

      final data = body['data'];

      if (data is! Map) {
        throw Exception('Data laporan tidak ditemukan dalam respons server.');
      }

      return Map<String, dynamic>.from(data);
    } on TimeoutException {
      throw Exception(
        'Pengiriman membutuhkan waktu terlalu lama. '
        'Periksa riwayat laporan sebelum mencoba mengirim ulang.',
      );
    } on SocketException {
      throw Exception(
        'Tidak dapat terhubung ke server. Periksa koneksi internet kamu.',
      );
    } finally {
      isSubmitting.value = false;
    }
  }
}
