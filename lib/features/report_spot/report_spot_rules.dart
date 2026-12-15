import 'package:latlong2/latlong.dart';

import '../../core/utils/geo_utils.dart';
import '../../models/parking_report.dart';
import 'report_spot_settings.dart';

/// The product rules of a new report (FR-11, FR-12), as plain functions
/// with no network and no clock, so every rule can be unit-tested.
class ReportSpotRules {
  ReportSpotRules._(); // Only static members; never instantiated.

  /// Validity rule T (FR-11): a report expires at the expected departure
  /// time plus the grace window G. [serverNow] is the SERVER's time.
  static DateTime expiresAt({
    required DateTime serverNow,
    required int departureMinutes,
  }) {
    return serverNow.add(
      Duration(minutes: departureMinutes + ReportSpotSettings.graceMinutes),
    );
  }

  /// FR-12: the position must be accurate to A meters or better.
  /// An unknown accuracy is not accepted.
  static bool isAccurateEnough(double? accuracyMeters) {
    return accuracyMeters != null &&
        accuracyMeters <= ReportSpotSettings.maxAccuracyMeters;
  }

  /// FR-12: true when one of the driver's own active reports is closer
  /// than R meters to [position].
  static bool hasActiveReportNearby(
    LatLng position,
    List<ParkingReport> myActiveReports,
  ) {
    return myActiveReports.any(
      (report) =>
          GeoUtils.distanceInMeters(
            position,
            LatLng(report.latitude, report.longitude),
          ) <
          ReportSpotSettings.duplicateRadiusMeters,
    );
  }

  /// The note as saved: trimmed, cut to the maximum length, or null when
  /// empty.
  static String? cleanNote(String? note) {
    final text = note?.trim() ?? '';
    if (text.isEmpty) return null;
    return text.length > ReportSpotSettings.maxNoteLength
        ? text.substring(0, ReportSpotSettings.maxNoteLength)
        : text;
  }
}
