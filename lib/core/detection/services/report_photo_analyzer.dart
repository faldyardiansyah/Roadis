import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';

import '../models/report_photo_analysis.dart';
import 'detection_service.dart';
import 'groq_service.dart';

class ReportPhotoAnalyzer {
  ReportPhotoAnalyzer({
    required this.original,
    required Future<ReportEngineResult> Function() detectYolo,
    required Future<ReportEngineResult> Function() detectGroq,
  }) : _engines = {
         ReportAiEngine.yolo: detectYolo,
         ReportAiEngine.groq: detectGroq,
       };

  factory ReportPhotoAnalyzer.forReport(XFile original, DetectionService yolo) {
    Future<Uint8List>? photoBytes;
    Future<Uint8List> readPhoto() async {
      try {
        return await (photoBytes ??= original.readAsBytes());
      } catch (_) {
        photoBytes = null;
        rethrow;
      }
    }

    return ReportPhotoAnalyzer(
      original: original,
      detectYolo: () async {
        await yolo.loadModel();
        final bytes = await readPhoto();
        final detections = await yolo.detect(bytes);
        XFile? annotatedPhoto;
        if (detections.isNotEmpty) {
          try {
            final annotated = yolo.drawDetections(bytes, detections);
            if (annotated.length <= _maxUploadPhotoBytes) {
              final file = File('${original.path}_det.jpg');
              await file.writeAsBytes(annotated);
              annotatedPhoto = XFile(file.path);
            }
          } catch (_) {
            // The original photo is still usable if annotation fails.
          }
        }
        return ReportEngineResult(
          model: DetectionService.modelName,
          detections: detections,
          annotatedPhoto: annotatedPhoto,
        );
      },
      detectGroq: () async {
        final result = await GroqService.detectRoadDamage(
          await readPhoto(),
          filename: original.name,
        );
        return ReportEngineResult(model: result.aiModel, detections: [result]);
      },
    );
  }

  static const _maxUploadPhotoBytes = 5 * 1024 * 1024;

  final XFile original;
  final Map<ReportAiEngine, Future<ReportEngineResult> Function()> _engines;
  final _requests = <ReportAiEngine, Future<ReportEngineResult>>{};

  Future<ReportPhotoAnalysis> analyze(
    ReportAiEngine requested, {
    void Function(ReportAiEngine)? onAttempt,
  }) async {
    for (final engine in [requested, requested.alternative]) {
      onAttempt?.call(engine);
      try {
        final result = await _request(engine);
        return ReportPhotoAnalysis.completed(
          original: original,
          requestedEngine: requested,
          provider: engine,
          result: result,
        );
      } catch (_) {
        // An unavailable engine gives the other engine one chance.
      }
    }
    return ReportPhotoAnalysis.failed(original, requested);
  }

  Future<ReportEngineResult> _request(ReportAiEngine engine) async {
    final previous = _requests[engine];
    if (previous != null) return previous;
    final request = Future.sync(_engines[engine]!);
    _requests[engine] = request;
    try {
      return await request;
    } catch (_) {
      _requests.remove(engine);
      rethrow;
    }
  }
}
