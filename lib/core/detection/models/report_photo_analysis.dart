import 'dart:convert';

import 'package:camera/camera.dart';

import 'detection_result.dart';

enum ReportAiEngine {
  yolo('YOLO'),
  groq('Groq AI');

  const ReportAiEngine(this.label);

  final String label;

  ReportAiEngine get alternative => this == yolo ? groq : yolo;
}

class ReportEngineResult {
  ReportEngineResult({
    required this.model,
    required List<DetectionResult> detections,
    this.annotatedPhoto,
  }) : detections = List.unmodifiable(detections);

  final String model;
  final List<DetectionResult> detections;
  final XFile? annotatedPhoto;

  DetectionResult? get primary => detections.isEmpty ? null : detections.first;
}

class ReportPhotoAnalysis {
  const ReportPhotoAnalysis.manual(this.original)
    : requestedEngine = null,
      provider = null,
      result = null;

  const ReportPhotoAnalysis.completed({
    required this.original,
    required ReportAiEngine this.requestedEngine,
    required ReportAiEngine this.provider,
    required ReportEngineResult this.result,
  });

  const ReportPhotoAnalysis.failed(
    this.original,
    ReportAiEngine this.requestedEngine,
  ) : provider = null,
      result = null;

  static const _maxDetectionsBytes = 32 * 1024;
  static const _severityValues = {'ringan', 'sedang', 'berat'};

  final XFile original;
  final ReportAiEngine? requestedEngine;
  final ReportAiEngine? provider;
  final ReportEngineResult? result;

  XFile get image => result?.annotatedPhoto ?? original;
  DetectionResult? get primary => result?.primary;
  bool get bothEnginesFailed => requestedEngine != null && provider == null;
  bool get fallbackUsed =>
      requestedEngine != null && requestedEngine != provider;

  String? get severityEstimate {
    final detection = primary;
    final estimate = detection?.severityEstimate;
    return provider == ReportAiEngine.groq &&
            detection?.hasDamage == true &&
            _severityValues.contains(estimate)
        ? estimate
        : null;
  }

  /// Estimasi tingkat keparahan untuk ditampilkan di UI (Groq atau heuristik YOLO).
  String? get displaySeverityEstimate {
    final groqEstimate = severityEstimate;
    if (groqEstimate != null) return groqEstimate;

    final detection = primary;
    if (detection == null || !detection.hasDamage) return null;

    final damageCount =
        result?.detections.where((d) => d.hasDamage).length ?? 1;
    final cls = detection.className;
    final conf = detection.confidence;

    if (cls == 'pothole' || cls == 'alligator cracking' || cls == 'rutting') {
      if (conf >= 0.80 || damageCount >= 2) return 'berat';
      return 'sedang';
    }
    if (cls == 'patching') {
      return damageCount >= 3 ? 'sedang' : 'ringan';
    }
    if (conf >= 0.85 && damageCount >= 2) return 'berat';
    if (conf >= 0.65) return 'sedang';
    return 'ringan';
  }

  Map<String, String> multipartFields() {
    final requested = requestedEngine;
    if (requested == null) return {};

    final fields = {
      'ai_requested_engine': requested.name,
      'ai_fallback_used': fallbackUsed.toString(),
      if (fallbackUsed)
        'ai_fallback_reason': bothEnginesFailed
            ? 'both_engines_failed'
            : '${requested.name}_failed',
    };
    final engine = provider;
    final analysis = result;
    if (engine == null || analysis == null) return fields;

    fields['ai_provider'] = engine.name;
    fields['ai_model'] = analysis.model;

    final detection = analysis.primary;
    if (detection != null) {
      if (_validConfidence(detection.confidence)) {
        fields['ai_confidence'] = detection.confidence.toStringAsFixed(4);
        fields['ai_confidence_type'] = engine == ReportAiEngine.yolo
            ? 'model_score'
            : 'self_reported';
      }
      if (detection.hasDamage) fields['ai_damage_type'] = detection.className;
    }
    final estimate = severityEstimate;
    if (estimate != null) fields['ai_severity_estimate'] = estimate;
    final detections = _encodeDetections(analysis.detections, engine);
    if (detections != null) fields['ai_detections'] = detections;
    return fields;
  }

  static bool _validConfidence(double score) =>
      score.isFinite && score >= 0 && score <= 1;

  static String? _encodeDetections(
    List<DetectionResult> detections,
    ReportAiEngine engine,
  ) {
    final encoded = <String>[];
    var size = 2; // Array brackets.
    for (final detection in detections) {
      if (!detection.hasDamage) continue;
      final entry = <String, Object>{
        'class_name': detection.className,
        if (_validConfidence(detection.confidence))
          'confidence': detection.confidence,
      };
      if (engine == ReportAiEngine.yolo) {
        final x1 = detection.x1;
        final y1 = detection.y1;
        final x2 = detection.x2;
        final y2 = detection.y2;
        if ([x1, y1, x2, y2].every((value) => value.isFinite) &&
            x1 >= 0 &&
            y1 >= 0 &&
            x2 > x1 &&
            y2 > y1) {
          entry['bbox'] = {
            'x1': x1,
            'y1': y1,
            'x2': x2,
            'y2': y2,
            'coordinate_space': 'oriented_image_pixels',
          };
        }
      } else {
        entry['is_road'] = detection.isRoad;
        final description = detection.description;
        if (description != null && description.isNotEmpty) {
          entry['description'] = description;
        }
      }
      final json = jsonEncode(entry);
      final nextSize = utf8.encode(json).length + (encoded.isEmpty ? 0 : 1);
      if (size + nextSize > _maxDetectionsBytes) break;
      size += nextSize;
      encoded.add(json);
    }
    return encoded.isEmpty ? null : '[${encoded.join(',')}]';
  }
}
