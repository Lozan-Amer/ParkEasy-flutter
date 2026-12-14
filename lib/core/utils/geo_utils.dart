import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

/// A rectangle on the map (minimum / maximum latitude and longitude).
/// Used to ask the server only for reports in the area we need (NFR-2).
class GeoBounds {
  const GeoBounds({
    required this.minLatitude,
    required this.maxLatitude,
    required this.minLongitude,
    required this.maxLongitude,
  });

  final double minLatitude;
  final double maxLatitude;
  final double minLongitude;
  final double maxLongitude;
}

/// Small, pure geography helpers. "Pure" means no network, no device,
/// no state: easy to understand and easy to unit-test.
class GeoUtils {
  GeoUtils._();

  static const Distance _distance = Distance();

  /// Distance in meters between two points (great-circle distance).
  static double distanceInMeters(LatLng from, LatLng to) {
    return _distance.as(LengthUnit.Meter, from, to);
  }

  /// The smallest rectangle that contains a circle of [radiusMeters]
  /// around [center]. The server filters by this rectangle, and the app
  /// then keeps only the reports that are really inside the circle.
  static GeoBounds boundingBox(LatLng center, double radiusMeters) {
    const metersPerDegreeLatitude = 111320.0;
    // The Earth is not a perfect sphere, so "meters per degree" changes a
    // little. A 2% margin makes sure no report at the edge is left out;
    // the exact circle check is done afterwards anyway.
    final paddedRadius = radiusMeters * 1.02;
    final latDelta = paddedRadius / metersPerDegreeLatitude;
    // A degree of longitude gets shorter as we move away from the equator.
    final lngDelta =
        paddedRadius /
        (metersPerDegreeLatitude * math.cos(center.latitude * math.pi / 180));
    return GeoBounds(
      minLatitude: center.latitude - latDelta,
      maxLatitude: center.latitude + latDelta,
      minLongitude: center.longitude - lngDelta,
      maxLongitude: center.longitude + lngDelta,
    );
  }

  /// Hebrew text for a radius or distance: "500 מ׳", "2 ק״מ", "1.5 ק״מ"
  /// or "84 ק״מ".
  static String formatDistance(double meters) {
    if (meters < 1000) {
      return '${meters.round()} מ׳';
    }
    final km = meters / 1000;
    // From 10 km on, a decimal adds nothing: "84 ק״מ", not "83.7 ק״מ".
    final text = km >= 10 || km == km.roundToDouble()
        ? km.toStringAsFixed(0)
        : km.toStringAsFixed(1);
    return '$text ק״מ';
  }

  /// [points] plus their mirror images around [center]. Fitting the map
  /// to these keeps [center] in the middle while every point is visible.
  static List<LatLng> mirroredAround(LatLng center, List<LatLng> points) => [
    center,
    for (final p in points) ...[
      p,
      LatLng(
        2 * center.latitude - p.latitude,
        2 * center.longitude - p.longitude,
      ),
    ],
  ];
}
