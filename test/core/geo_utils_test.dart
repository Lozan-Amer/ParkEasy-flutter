import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:parkeasy_app/core/utils/geo_utils.dart';

void main() {
  const center = LatLng(32.7, 35.5); // near Kinneret

  test('distanceInMeters: one hundredth of a degree north is about 1.1 km', () {
    final meters = GeoUtils.distanceInMeters(center, const LatLng(32.71, 35.5));
    expect(meters, closeTo(1110, 10));
  });

  test('boundingBox contains the points at the edge of the circle', () {
    const radius = 2000.0;
    final box = GeoUtils.boundingBox(center, radius);

    // Points exactly 2 km north and east of the center.
    const distance = Distance();
    final north = distance.offset(center, radius, 0);
    final east = distance.offset(center, radius, 90);

    expect(north.latitude, lessThanOrEqualTo(box.maxLatitude));
    expect(east.longitude, lessThanOrEqualTo(box.maxLongitude));
    expect(box.minLatitude, lessThan(center.latitude));
    expect(box.minLongitude, lessThan(center.longitude));
  });

  test('formatDistance writes meters and kilometers in Hebrew', () {
    expect(GeoUtils.formatDistance(350), '350 מ׳');
    expect(GeoUtils.formatDistance(2000), '2 ק״מ');
    expect(GeoUtils.formatDistance(1500), '1.5 ק״מ');
    expect(GeoUtils.formatDistance(83700), '84 ק״מ');
  });

  test('mirroredAround keeps the center in the middle of all points', () {
    const center = LatLng(32.0, 34.8);
    final points = GeoUtils.mirroredAround(center, [
      const LatLng(32.03, 34.81),
    ]);
    expect(points.length, 3);
    expect(points[2].latitude, closeTo(31.97, 1e-9));
    expect(points[2].longitude, closeTo(34.79, 1e-9));
  });
}
