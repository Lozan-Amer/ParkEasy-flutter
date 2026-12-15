import 'dart:async';

import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/utils/geo_utils.dart';
import '../../models/parking_report.dart';
import '../map/map_settings.dart';

/// Thrown when the reports could not be loaded (no network, server error,
/// or no answer in time). The screen shows an error message with "נסה שוב".
class ReportsLoadException implements Exception {
  const ReportsLoadException(this.cause);

  final Object cause;

  @override
  String toString() => 'ReportsLoadException: $cause';
}

/// A report together with its distance from the reference point.
class NearbyReport {
  const NearbyReport({required this.report, required this.distanceMeters});

  final ParkingReport report;
  final double distanceMeters;
}

/// Reads parking reports from Supabase (table `parking_spots`).
///
/// Read-only: creating and changing reports is done by the report
/// features (report_spot, report_actions).
class ReportsService {
  ReportsService({this.client});

  /// Can be passed in tests; when null the app's Supabase client is used.
  final SupabaseClient? client;

  SupabaseClient get _supabase => client ?? Supabase.instance.client;

  /// Active reports within [radiusMeters] of [center], nearest first.
  ///
  /// The server does most of the filtering (NFR-2, NFR-11):
  ///  * only status 'available' (active),
  ///  * only reports whose `expires_at` is after the SERVER's current time
  ///    ('now' is evaluated by the database, so a wrong phone clock
  ///    cannot bring back an expired report),
  ///  * only rows inside the rectangle around the circle.
  /// The app then keeps the rows inside the circle and sorts by distance.
  Future<List<NearbyReport>> fetchActiveReportsNear(
    LatLng center,
    double radiusMeters,
  ) async {
    final box = GeoUtils.boundingBox(center, radiusMeters);

    final List<Map<String, dynamic>> rows;
    try {
      rows = await _supabase
          .from('parking_spots')
          .select(ParkingReport.selectColumns)
          .eq('status', ParkingReport.activeStatus)
          .gt('expires_at', 'now')
          .gte('latitude', box.minLatitude)
          .lte('latitude', box.maxLatitude)
          .gte('longitude', box.minLongitude)
          .lte('longitude', box.maxLongitude)
          .timeout(MapSettings.reportsRequestTimeout);
    } catch (error) {
      throw ReportsLoadException(error);
    }

    return filterAndSortByDistance(
      rows.map(ParkingReport.fromMap).toList(),
      center,
      radiusMeters,
    );
  }

  /// Keeps only reports inside the circle and sorts them, nearest first.
  /// Separate and static so it can be unit-tested without a server.
  static List<NearbyReport> filterAndSortByDistance(
    List<ParkingReport> reports,
    LatLng center,
    double radiusMeters,
  ) {
    final nearby = <NearbyReport>[];
    for (final report in reports) {
      final distance = GeoUtils.distanceInMeters(
        center,
        LatLng(report.latitude, report.longitude),
      );
      if (distance <= radiusMeters) {
        nearby.add(NearbyReport(report: report, distanceMeters: distance));
      }
    }
    nearby.sort((a, b) => a.distanceMeters.compareTo(b.distanceMeters));
    return nearby;
  }
}
