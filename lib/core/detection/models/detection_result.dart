class DetectionResult {
  final int classId;
  final String className;
  final String displayName;
  final double confidence;
  final double x1, y1, x2, y2;
  final String? severityEstimate;
  final bool isRoad;
  final String aiModel;
  final String? description;

  DetectionResult({
    required this.classId,
    required this.className,
    required this.displayName,
    required this.confidence,
    required this.x1,
    required this.y1,
    required this.x2,
    required this.y2,
    this.severityEstimate,
    this.isRoad = true,
    required this.aiModel,
    this.description,
  });

  bool get hasDamage => isRoad && kYoloClassNames.contains(className);

  String get confidencePercent => '${(confidence * 100).round()}%';
}

// ini buat daftar kelas yang bisa dideteksi
const List<String> kYoloClassNames = [
  'alligator cracking',
  'edge cracking',
  'longitudinal cracking',
  'patching',
  'pothole',
  'rutting',
  'transverse cracking',
];

// buat tanslate daftar kelasnya ke Indonesia
const Map<String, String> kClassDisplayNames = {
  'alligator cracking': 'Retak Buaya',
  'edge cracking': 'Retak Tepi',
  'longitudinal cracking': 'Retak Memanjang',
  'patching': 'Tambalan',
  'pothole': 'Lubang Jalan',
  'rutting': 'Jalan Bergelombang',
  'transverse cracking': 'Retak Melintang',
};
