import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:parkeasy_app/features/reports/reports_service.dart';

import '../../helpers/test_data.dart';

void main() {
  const center = LatLng(32.7, 35.5);

  test('keeps only reports inside the radius, nearest first', () {
    final far = makeReport(id: 'far', latitude: 32.7 + 0.03); // ~3.3 km
    final near = makeReport(id: 'near', latitude: 32.7 + 0.002); // ~220 m
    final middle = makeReport(id: 'middle', latitude: 32.7 + 0.01); // ~1.1 km

    final result = ReportsService.filterAndSortByDistance(
      [far, middle, near],
      center,
      2000,
    );

    expect(result.map((n) => n.report.id), ['near', 'middle']);
    expect(result.first.distanceMeters, closeTo(222, 5));
  });

  test('an empty list stays empty', () {
    expect(ReportsService.filterAndSortByDistance([], center, 2000), isEmpty);
  });
}
