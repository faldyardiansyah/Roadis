class MapMarkerModel {
  const MapMarkerModel({
    required this.id,
    required this.latitude,
    required this.longitude,
    required this.tipeKerusakan,
    required this.status,
    required this.jenisJalan,
    this.wilayahNama,
    this.severity,
  });

  final int id;
  final double latitude;
  final double longitude;
  final String tipeKerusakan;
  final String status;
  final String jenisJalan;
  final String? wilayahNama;
  final String? severity;

  factory MapMarkerModel.fromJson(Map<String, dynamic> json) {
    final wilayah = json['wilayah_nama'] as String?;
    return MapMarkerModel(
      id: json['id'] as int,
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      tipeKerusakan: json['tipe_kerusakan'] as String,
      status: json['status'] as String,
      jenisJalan: (json['jenis_jalan'] as String).trim().toLowerCase(),
      wilayahNama: wilayah == '' ? null : wilayah,
      severity: json['severity'] as String?,
    );
  }

  static List<MapMarkerModel> parseList(Object? data) {
    if (data is! List) return [];
    return data
        .whereType<Map<String, dynamic>>()
        .where((row) => row['status'] == 'proses' || row['status'] == 'selesai')
        .map(MapMarkerModel.fromJson)
        .toList();
  }
}
