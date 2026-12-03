import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:latlong2/latlong.dart';
import 'package:roadis/core/detection/models/report_photo_analysis.dart';
import 'package:roadis/core/laporan/models/wilayah_model.dart';
import 'package:roadis/modules/camera/controllers/report_form_controller.dart';

class _ReportFormWithSyntheticRoadCheck extends ReportFormController {
  final checked = <LatLng>[];

  @override
  Future<void> checkRoad(LatLng point) async {
    checked.add(point);
  }
}

void main() {
  late _ReportFormWithSyntheticRoadCheck controller;
  late XFile photo;

  setUp(() {
    controller = Get.put(_ReportFormWithSyntheticRoadCheck());
    photo = XFile.fromData(
      Uint8List.fromList([1, 2, 3]),
      name: 'synthetic.jpg',
    );
  });

  tearDown(Get.reset);

  test(
    'without GPS the photo survives and submit requires a manual point',
    () async {
      controller.initialize(
        photoAnalysis: ReportPhotoAnalysis.manual(photo),
        position: null,
        wilayahList: [WilayahModel(id: 3, nama: 'Wilayah Uji')],
      );
      expect(controller.photoAnalysis.original, same(photo));
      expect(controller.pickedPoint.value, isNull);
      expect(controller.checked, isEmpty);
      controller.selectWilayah(3);
      await expectLater(
        controller.submitReport(),
        throwsA(predicate((error) => error.toString().contains('Ketuk peta'))),
      );

      const manual = LatLng(-6.34, 108.33);
      controller.onMapTap(manual);
      expect(controller.pickedPoint.value, manual);
      expect(controller.checked, [manual]);
      expect(controller.selectedWilayahId.value, 3);
      expect(await controller.photoAnalysis.image.readAsBytes(), [1, 2, 3]);
    },
  );

  test('with GPS the report keeps its original snap and adjustment radius', () {
    final fix = Position(
      latitude: -6.34,
      longitude: 108.33,
      timestamp: DateTime.utc(2026),
      accuracy: 4,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );
    controller.initialize(
      photoAnalysis: ReportPhotoAnalysis.manual(photo),
      position: fix,
      wilayahList: [],
    );
    const initial = LatLng(-6.34, 108.33);
    expect(controller.pickedPoint.value, initial);
    controller.onMapTap(const LatLng(-6.44, 108.43));
    expect(
      const Distance().distance(initial, controller.pickedPoint.value!),
      lessThanOrEqualTo(ReportFormController.maxShiftMeters + 1),
    );
    expect(controller.checked, hasLength(2));
  });
}
