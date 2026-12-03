import 'dart:convert';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:roadis/core/api_config.dart';
import 'package:roadis/core/detection/models/detection_result.dart';
import 'package:roadis/core/detection/models/report_photo_analysis.dart';
import 'package:roadis/core/detection/services/detection_service.dart';
import 'package:roadis/core/detection/services/groq_service.dart';
import 'package:roadis/core/detection/services/report_photo_analyzer.dart';
import 'package:roadis/modules/camera/controllers/report_form_controller.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  final photo = Uint8List.fromList([1, 2, 3]);
  late Directory storageDir;
  late GetStorage storage;
  final analysis = {
    'is_road': true,
    'damage_type': 'pothole',
    'severity': 'sedang',
    'confidence': 0.91,
    'description': 'Lubang terlihat pada permukaan jalan.',
    'ai_model': 'groq_qwen3.8-27b',
  };

  setUpAll(() async {
    storageDir = await Directory.systemTemp.createTemp('roadis-ai-test-');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(pathProvider, (
      call,
    ) async {
      if (call.method == 'getApplicationDocumentsDirectory') {
        return storageDir.path;
      }
      throw MissingPluginException(call.method);
    });
    await GetStorage.init();
    storage = GetStorage();
  });
  setUp(() => storage.writeInMemory('token', 'mock-citizen-session'));
  tearDownAll(() async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(pathProvider, null);
    // GetStorage holds the file open for the lifetime of the process.
    if (!Platform.isWindows) {
      for (final entry in storageDir.listSync().whereType<File>()) {
        await entry.delete();
      }
      await storageDir.delete();
    }
  });

  MockClient responding(Map<String, Object> data) => MockClient(
    (_) async =>
        http.Response(jsonEncode({'status': 'success', 'data': data}), 200),
  );

  test('sends one multipart photo with JWT to the ROADIS backend', () async {
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url, Uri.parse('${ApiConfig.baseUrl}/warga/ai/analyze'));
      expect(request.headers['authorization'], 'Bearer mock-citizen-session');
      expect(
        request.headers['content-type'],
        startsWith('multipart/form-data;'),
      );
      expect(request.body, contains('name="foto"; filename="jalan.jpg"'));
      expect(request.bodyBytes, containsAllInOrder(photo));
      return http.Response(
        jsonEncode({'status': 'success', 'data': analysis}),
        200,
      );
    });
    final result = await GroqService.detectRoadDamage(
      photo,
      filename: 'jalan.jpg',
      client: client,
    );
    expect(result.className, 'pothole');
    expect(result.displayName, 'Lubang Jalan');
    expect(result.confidence, 0.91);
    expect(result.severityEstimate, 'sedang');
    expect(result.description, analysis['description']);
    expect(result.aiModel, analysis['ai_model']);
  });

  test(
    'valid no-damage and non-road results are distinct from a failure',
    () async {
      final noDamage = {
        ...analysis,
        'damage_type': 'none',
        'severity': 'belum_dinilai',
        'confidence': 0,
      };
      for (final isRoad in [true, false]) {
        final result = await GroqService.detectRoadDamage(
          photo,
          filename: 'jalan.jpg',
          client: responding({...noDamage, 'is_road': isRoad}),
        );
        expect(result.isRoad, isRoad);
        expect(result.className, 'none');
        expect(result.hasDamage, isFalse);
        expect(result.severityEstimate, isNull);
        expect(result.confidence, 0);
      }
    },
  );

  test(
    'missing is_road and unavailable service produce safe failures',
    () async {
      final client = responding({...analysis}..remove('is_road'));
      await expectLater(
        GroqService.detectRoadDamage(
          photo,
          filename: 'jalan.jpg',
          client: client,
        ),
        throwsA(isA<GroqAnalysisException>()),
      );

      final unavailable = MockClient(
        (_) async => http.Response('internal provider detail', 503),
      );
      await expectLater(
        GroqService.detectRoadDamage(
          photo,
          filename: 'jalan.jpg',
          client: unavailable,
        ),
        throwsA(
          isA<GroqAnalysisException>().having(
            (error) => error.message,
            'message',
            isNot(contains('internal provider detail')),
          ),
        ),
      );
    },
  );

  test('rejects confidence outside the Backend range', () async {
    for (final score in [-0.01, 1.01, '0.9']) {
      await expectLater(
        GroqService.detectRoadDamage(
          photo,
          filename: 'jalan.jpg',
          client: responding({...analysis, 'confidence': score}),
        ),
        throwsA(isA<GroqAnalysisException>()),
      );
    }
  });

  test(
    'reports rate limits and upstream failures without provider details',
    () async {
      for (final (status, message) in [
        (429, 'Layanan analisis foto sedang sibuk. Coba lagi sebentar.'),
        (500, 'Layanan analisis foto belum dapat digunakan.'),
      ]) {
        await expectLater(
          GroqService.detectRoadDamage(
            photo,
            filename: 'jalan.jpg',
            client: MockClient(
              (_) async => http.Response('private provider detail', status),
            ),
          ),
          throwsA(
            isA<GroqAnalysisException>().having(
              (error) => error.message,
              'message',
              message,
            ),
          ),
        );
      }
    },
  );

  test('does not send the photo if the user session is missing', () async {
    storage.writeInMemory('token', '');
    await expectLater(
      GroqService.detectRoadDamage(
        photo,
        filename: 'jalan.jpg',
        client: MockClient((_) async => fail('request without JWT')),
      ),
      throwsA(isA<GroqAnalysisException>()),
    );
  });

  group('Per-photo analysis and report upload', () {
    late XFile original;
    late XFile annotated;

    setUp(() async {
      final directory = await storageDir.createTemp('photo-');
      final originalFile = await File('${directory.path}/jalan.jpg')
          .writeAsBytes(photo);
      final annotatedFile = await File('${directory.path}/detected.jpg')
          .writeAsBytes([4, 5, 6]);
      addTearDown(() async {
        await originalFile.delete();
        await annotatedFile.delete();
        await directory.delete();
      });
      original = XFile(originalFile.path);
      annotated = XFile(annotatedFile.path);
    });

    DetectionResult yoloDetection({double confidence = 0.99}) =>
        DetectionResult(
          classId: 4,
          className: 'pothole',
          displayName: 'Lubang Jalan',
          confidence: confidence,
          x1: 1,
          y1: 2,
          x2: 5,
          y2: 6,
          aiModel: DetectionService.modelName,
        );

    ReportEngineResult makeYolo() => ReportEngineResult(
      model: DetectionService.modelName,
      detections: [yoloDetection()],
      annotatedPhoto: annotated,
    );

    Future<ReportEngineResult> makeGroq([Map<String, Object>? result]) async {
      final detection = await GroqService.detectRoadDamage(
        photo,
        filename: original.name,
        client: responding(result ?? analysis),
      );
      return ReportEngineResult(
        model: detection.aiModel,
        detections: [detection],
      );
    }

    Future<Map<String, String>> submit(
      ReportPhotoAnalysis result, {
      required String filename,
    }) async {
      final form = ReportFormController()..onInit();
      addTearDown(form.onClose);
      form.setPhotoAnalysis(result);
      form.selectedWilayahId.value = 1;
      form.pickedPoint.value = const LatLng(-6.3, 108.3);
      form.judulController.text = 'Laporan kerusakan';
      form.deskripsiController.text = 'Kerusakan ditemukan warga.';
      form.selectedType.value = 'Lubang Jalan';
      final sent = <String, String>{};
      var submissions = 0;
      final saved = await http.runWithClient(
        () async {
          final pending = form.submitReport();
          expect(await form.submitReport(), isNull);
          return pending;
        },
        () => MockClient((request) async {
          submissions++;
          expect(request.method, 'POST');
          expect(request.url.path, endsWith('/warga/laporan'));
          expect(
            request.headers['authorization'],
            'Bearer mock-citizen-session',
          );
          expect(request.body, contains('name="foto"; filename="$filename"'));
          expect(
            request.bodyBytes,
            containsAllInOrder(filename == 'jalan.jpg' ? photo : [4, 5, 6]),
          );
          final fields = RegExp('name="([^"]+)"\\r\\n\\r\\n([^\\r\\n]*)');
          for (final match in fields.allMatches(request.body)) {
            sent[match[1]!] = match[2]!;
          }
          expect(sent['judul'], 'Laporan kerusakan');
          expect(sent['deskripsi'], 'Kerusakan ditemukan warga.');
          expect(sent['tipe_kerusakan'], 'Lubang Jalan');
          expect(sent['wilayah_id'], '1');
          expect(sent['latitude'], '-6.3');
          expect(sent['longitude'], '108.3');
          for (final field in [
            'severity',
            'severity_verification_status',
            'severity_verified_by',
            'severity_verified_at',
            'severity_legacy',
          ]) {
            expect(sent, isNot(contains(field)));
          }
          return http.Response(
            '{"status":"success","data":{"id":1,"severity":null,'
            '"severity_verification_status":"pending"}}',
            200,
          );
        }),
      );
      expect(saved?['id'], 1);
      expect(submissions, 1);
      return sent;
    }

    test(
      'YOLO primary uploads its model score and original-space boxes',
      () async {
        var groqCalls = 0;
        final attempts = <ReportAiEngine>[];
        final worker = ReportPhotoAnalyzer(
          original: original,
          detectYolo: () async => makeYolo(),
          detectGroq: () {
            groqCalls++;
            return makeGroq();
          },
        );
        final result = await worker.analyze(
          ReportAiEngine.yolo,
          onAttempt: attempts.add,
        );
        expect(attempts, [ReportAiEngine.yolo]);
        expect(groqCalls, 0);
        expect(result.original, same(original));
        expect(result.image, same(annotated));
        final fields = await submit(result, filename: 'detected.jpg');
        expect(fields, containsPair('ai_requested_engine', 'yolo'));
        expect(fields, containsPair('ai_provider', 'yolo'));
        expect(fields, containsPair('ai_model', 'yolo11s'));
        expect(fields, containsPair('ai_confidence', '0.9900'));
        expect(fields, containsPair('ai_confidence_type', 'model_score'));
        expect(fields, containsPair('ai_damage_type', 'pothole'));
        expect(fields, containsPair('ai_fallback_used', 'false'));
        expect(fields, isNot(contains('ai_severity_estimate')));
        expect(fields, isNot(contains('ai_fallback_reason')));
        expect(jsonDecode(fields['ai_detections']!), [
          {
            'class_name': 'pothole',
            'confidence': 0.99,
            'bbox': {
              'x1': 1,
              'y1': 2,
              'x2': 5,
              'y2': 6,
              'coordinate_space': 'oriented_image_pixels',
            },
          },
        ]);
      },
    );

    test(
      'Groq primary uploads its estimate at low self-reported confidence',
      () async {
        var yoloCalls = 0;
        final attempts = <ReportAiEngine>[];
        final worker = ReportPhotoAnalyzer(
          original: original,
          detectYolo: () async {
            yoloCalls++;
            return makeYolo();
          },
          detectGroq: () => makeGroq({...analysis, 'confidence': 0.34}),
        );
        final result = await worker.analyze(
          ReportAiEngine.groq,
          onAttempt: attempts.add,
        );
        expect(attempts, [ReportAiEngine.groq]);
        expect(yoloCalls, 0);
        final fields = await submit(result, filename: 'jalan.jpg');
        expect(fields, containsPair('ai_requested_engine', 'groq'));
        expect(fields, containsPair('ai_provider', 'groq'));
        expect(fields, containsPair('ai_model', analysis['ai_model']));
        expect(fields, containsPair('ai_confidence', '0.3400'));
        expect(fields, containsPair('ai_confidence_type', 'self_reported'));
        expect(fields, containsPair('ai_severity_estimate', 'sedang'));
        expect(fields, containsPair('ai_fallback_used', 'false'));
        expect(jsonDecode(fields['ai_detections']!), [
          {
            'class_name': 'pothole',
            'confidence': 0.34,
            'is_road': true,
            'description': analysis['description'],
          },
        ]);
      },
    );

    test('parallel reports keep each photo and its own Groq result', () async {
      final other = XFile('other-road.jpg');
      final one = ReportPhotoAnalyzer(
        original: original,
        detectYolo: () async => makeYolo(),
        detectGroq: () => makeGroq({...analysis, 'confidence': 0.24}),
      );
      final two = ReportPhotoAnalyzer(
        original: other,
        detectYolo: () async => makeYolo(),
        detectGroq: () => makeGroq({...analysis, 'confidence': 0.86}),
      );
      final results = await Future.wait([
        one.analyze(ReportAiEngine.groq),
        two.analyze(ReportAiEngine.groq),
      ]);
      expect(results[0].original, same(original));
      expect(results[1].original, same(other));
      expect(results[0].multipartFields()['ai_confidence'], '0.2400');
      expect(results[1].multipartFields()['ai_confidence'], '0.8600');
    });

    for (final requested in ReportAiEngine.values) {
      test('${requested.name} failure uses only the alternative', () async {
        var yoloCalls = 0;
        var groqCalls = 0;
        final attempts = <ReportAiEngine>[];
        final worker = ReportPhotoAnalyzer(
          original: original,
          detectYolo: () async {
            yoloCalls++;
            if (requested == ReportAiEngine.yolo) {
              throw StateError('mock model unavailable');
            }
            return makeYolo();
          },
          detectGroq: () async {
            groqCalls++;
            if (requested == ReportAiEngine.groq) {
              throw const GroqAnalysisException('mock service unavailable');
            }
            return makeGroq();
          },
        );
        final result = await worker.analyze(requested, onAttempt: attempts.add);
        expect(attempts, [requested, requested.alternative]);
        expect(yoloCalls, 1);
        expect(groqCalls, 1);
        final usedYolo = result.provider == ReportAiEngine.yolo;
        final fields = await submit(
          result,
          filename: usedYolo ? 'detected.jpg' : 'jalan.jpg',
        );
        expect(fields, containsPair('ai_requested_engine', requested.name));
        expect(fields, containsPair('ai_provider', requested.alternative.name));
        expect(fields, containsPair('ai_fallback_used', 'true'));
        expect(
          fields,
          containsPair('ai_fallback_reason', '${requested.name}_failed'),
        );
        expect(
          fields['ai_model'],
          usedYolo ? DetectionService.modelName : analysis['ai_model'],
        );
        expect(fields['ai_severity_estimate'], usedYolo ? isNull : 'sedang');
      });

      test(
        '${requested.name} and alternative failure retain the original',
        () async {
          var yoloCalls = 0;
          var groqCalls = 0;
          final attempts = <ReportAiEngine>[];
          final worker = ReportPhotoAnalyzer(
            original: original,
            detectYolo: () async {
              yoloCalls++;
              throw StateError('mock model unavailable');
            },
            detectGroq: () async {
              groqCalls++;
              throw const GroqAnalysisException('mock service unavailable');
            },
          );
          final result = await worker.analyze(
            requested,
            onAttempt: attempts.add,
          );
          expect(attempts, [requested, requested.alternative]);
          expect(yoloCalls, 1);
          expect(groqCalls, 1);
          expect(result.image, same(original));
          expect(result.primary, isNull);
          expect(result.bothEnginesFailed, isTrue);
          final fields = await submit(result, filename: 'jalan.jpg');
          expect(
            Map.fromEntries(
              fields.entries.where((e) => e.key.startsWith('ai_')),
            ),
            {
              'ai_requested_engine': requested.name,
              'ai_fallback_used': 'true',
              'ai_fallback_reason': 'both_engines_failed',
            },
          );
        },
      );
    }

    test('submits a manual report without any AI metadata', () async {
      final fields = await submit(
        ReportPhotoAnalysis.manual(original),
        filename: 'jalan.jpg',
      );
      expect(fields.keys.where((key) => key.startsWith('ai_')), isEmpty);
    });

    test(
      'a Groq damage result can omit the estimate at confidence 1',
      () async {
        final worker = ReportPhotoAnalyzer(
          original: original,
          detectYolo: () async => fail('valid Groq result'),
          detectGroq: () => makeGroq({
            ...analysis,
            'severity': 'belum_dinilai',
            'confidence': 1,
          }),
        );
        final result = await worker.analyze(ReportAiEngine.groq);
        final fields = result.multipartFields();
        expect(fields['ai_damage_type'], 'pothole');
        expect(fields['ai_confidence'], '1.0000');
        expect(fields['ai_severity_estimate'], isNull);
      },
    );

    test('valid negative results do not trigger fallback', () async {
      final worker = ReportPhotoAnalyzer(
        original: original,
        detectYolo: () async => ReportEngineResult(
          model: DetectionService.modelName,
          detections: [],
        ),
        detectGroq: () => makeGroq({
          ...analysis,
          'damage_type': 'none',
          'severity': 'belum_dinilai',
          'confidence': 0,
          'is_road': false,
        }),
      );
      for (final requested in ReportAiEngine.values) {
        final attempts = <ReportAiEngine>[];
        final result = await worker.analyze(requested, onAttempt: attempts.add);
        final fields = result.multipartFields();
        expect(attempts, [requested]);
        expect(fields['ai_provider'], requested.name);
        expect(fields['ai_fallback_used'], 'false');
        expect(fields['ai_severity_estimate'], isNull);
        expect(fields['ai_detections'], isNull);
        expect(fields['ai_damage_type'], isNull);
        expect(
          fields['ai_confidence'],
          requested == ReportAiEngine.yolo ? isNull : '0.0000',
        );
      }
    });

    test(
      'changing engine reuses results for the same photo and keeps the draft',
      () async {
        var groqCalls = 0;
        final worker = ReportPhotoAnalyzer(
          original: original,
          detectYolo: () async => makeYolo(),
          detectGroq: () {
            groqCalls++;
            return makeGroq();
          },
        );
        final results = await Future.wait([
          worker.analyze(ReportAiEngine.groq),
          worker.analyze(ReportAiEngine.groq),
        ]);
        final form = ReportFormController()..onInit();
        addTearDown(form.onClose);
        form.setPhotoAnalysis(results.first);
        form.selectedType.value = 'Retak Buaya';
        form.judulController.text = 'Judul warga';
        form.deskripsiController.text = 'Deskripsi warga';
        form.setPhotoAnalysis(await worker.analyze(ReportAiEngine.yolo));
        expect(form.photoAnalysis.image, same(annotated));
        form.setPhotoAnalysis(await worker.analyze(ReportAiEngine.groq));
        expect(form.photoAnalysis.image, same(original));
        expect(form.photoAnalysis.multipartFields()['ai_provider'], 'groq');
        expect(form.selectedType.value, 'Retak Buaya');
        expect(form.judulController.text, 'Judul warga');
        expect(form.deskripsiController.text, 'Deskripsi warga');
        expect(groqCalls, 1);
      },
    );

    test('bounds detection JSON and omits non-finite confidence', () {
      final result = ReportPhotoAnalysis.completed(
        original: original,
        requestedEngine: ReportAiEngine.yolo,
        provider: ReportAiEngine.yolo,
        result: ReportEngineResult(
          model: DetectionService.modelName,
          detections: [
            yoloDetection(confidence: double.nan),
            ...List.filled(500, yoloDetection()),
          ],
        ),
      );
      final fields = result.multipartFields();
      expect(fields['ai_confidence'], isNull);
      expect(fields['ai_confidence_type'], isNull);
      final json = fields['ai_detections']!;
      final decoded = jsonDecode(json) as List;
      expect(utf8.encode(json).length, lessThanOrEqualTo(32 * 1024));
      expect(decoded.length, inInclusiveRange(2, 500));
      expect(decoded.first, isNot(contains('confidence')));
    });
  });
}
