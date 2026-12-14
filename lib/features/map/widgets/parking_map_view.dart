import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/utils/geo_utils.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/parking_report.dart';
import '../map_settings.dart';
import 'report_marker.dart';

/// The map itself: tiles, the driver's location and the report markers.
///
/// It only DRAWS what it is given. Deciding what to show (location, which
/// reports) is done by HomeScreen; this split keeps both parts simple.
class ParkingMapView extends StatelessWidget {
  /// Identifies the driver's location dot (used by the widget tests).
  static const Key userLocationDotKey = ValueKey('user-location-dot');

  /// Identifies the destination marker (feature 2).
  static const Key destinationMarkerKey = ValueKey('destination-marker');

  const ParkingMapView({
    super.key,
    required this.mapController,
    required this.reports,
    required this.onMapReady,
    this.userPosition,
    this.userAccuracyMeters,
    this.onReportTap,
    this.onGroupTap,
    this.showTiles = true,
    this.destination,
    this.destinationLabel,
    this.destinationRadiusMeters,
  });

  final MapController mapController;

  /// Active reports to show as markers (FR-7).
  final List<ParkingReport> reports;

  /// The driver's location (FR-4), or null when there is none (FR-5).
  final LatLng? userPosition;
  final double? userAccuracyMeters;

  final VoidCallback onMapReady;

  /// Opens the report details; connected in feature 3 (FR-13).
  final void Function(ParkingReport report)? onReportTap;

  /// Tapping a marker that stands for several reports at the same point.
  final void Function(List<ParkingReport> reports)? onGroupTap;

  /// Reports closer than this are drawn as one marker with a number:
  /// separate markers would cover each other completely.
  static const double samePointMeters = 3;

  /// Groups the reports that stand at (almost) the same point, keeping
  /// the given order inside each group.
  static List<List<ParkingReport>> groupByPoint(List<ParkingReport> reports) {
    final groups = <List<ParkingReport>>[];
    for (final report in reports) {
      final here = LatLng(report.latitude, report.longitude);
      final group = groups.where((g) {
        final first = g.first;
        return GeoUtils.distanceInMeters(
              LatLng(first.latitude, first.longitude),
              here,
            ) <
            samePointMeters;
      }).firstOrNull;
      if (group == null) {
        groups.add([report]);
      } else {
        group.add(report);
      }
    }
    return groups;
  }

  VoidCallback? _tapFor(List<ParkingReport> group) {
    if (group.length == 1) {
      final onTap = onReportTap;
      return onTap == null ? null : () => onTap(group.first);
    }
    final onTap = onGroupTap;
    return onTap == null ? null : () => onTap(group);
  }

  /// Widget tests turn the tiles off, because tests have no internet.
  final bool showTiles;

  /// The destination chosen in S-3 (feature 2, FR-6), its name for screen
  /// readers, and the radius drawn around it; null when there is none.
  final LatLng? destination;
  final String? destinationLabel;
  final double? destinationRadiusMeters;

  @override
  Widget build(BuildContext context) {
    final position = userPosition;

    // In a fast release start, Android can give the first frames a size of
    // zero. A map created then has no visible area and loads no tiles, and
    // stays empty until the driver moves it. So the map is created only
    // once it has a real size.
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.biggest.isEmpty) {
          return const ColoredBox(color: Color(0xFFE0E0E0));
        }
        return _buildMap(position);
      },
    );
  }

  Widget _buildMap(LatLng? position) {
    return FlutterMap(
      mapController: mapController,
      options: MapOptions(
        initialCenter: MapSettings.israelOverviewCenter,
        initialZoom: MapSettings.israelOverviewZoom,
        minZoom: 5,
        maxZoom: 19,
        onMapReady: onMapReady,
        // Turning the map by accident with two fingers is confusing in a car.
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
      ),
      children: [
        if (showTiles)
          TileLayer(
            urlTemplate: MapSettings.tileUrlTemplate,
            userAgentPackageName: MapSettings.tileUserAgentPackage,
            maxNativeZoom: 19,
          ),
        // The search area around the destination: shows which reports
        // are counted.
        if (destination != null && destinationRadiusMeters != null)
          CircleLayer(
            circles: [
              CircleMarker(
                point: destination!,
                radius: destinationRadiusMeters!,
                useRadiusInMeter: true,
                color: AppColors.oceanDeep.withValues(alpha: 0.05),
                borderColor: AppColors.oceanDeep.withValues(alpha: 0.45),
                borderStrokeWidth: 1.5,
              ),
            ],
          ),
        if (position != null) ...[
          // Light circle showing how accurate the GPS position is.
          if (userAccuracyMeters != null)
            CircleLayer(
              circles: [
                CircleMarker(
                  point: position,
                  radius: userAccuracyMeters!,
                  useRadiusInMeter: true,
                  color: AppColors.oceanTeal.withValues(alpha: 0.12),
                  borderColor: AppColors.oceanTeal.withValues(alpha: 0.35),
                  borderStrokeWidth: 1,
                ),
              ],
            ),
          MarkerLayer(
            markers: [
              Marker(
                point: position,
                width: 24,
                height: 24,
                child: Semantics(
                  key: userLocationDotKey,
                  label: 'המיקום שלך',
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.oceanTeal,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                      boxShadow: const [
                        BoxShadow(color: Color(0x55000000), blurRadius: 6),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
        MarkerLayer(
          markers: [
            for (final group in groupByPoint(reports))
              Marker(
                key: ValueKey(group.first.id),
                point: LatLng(group.first.latitude, group.first.longitude),
                width: ReportMarker.width,
                height: ReportMarker.height,
                // The whole marker sits above the point: the pin tip
                // touches the exact location of the report.
                alignment: Alignment.topCenter,
                child: ReportMarker(
                  report: group.first,
                  count: group.length,
                  onTap: _tapFor(group),
                ),
              ),
          ],
        ),
        // The destination is drawn above the reports, so it is never hidden.
        if (destination != null)
          MarkerLayer(
            markers: [
              Marker(
                point: destination!,
                width: 40,
                height: 48,
                alignment: Alignment.topCenter,
                child: Semantics(
                  key: destinationMarkerKey,
                  label: 'היעד: ${destinationLabel ?? ''}',
                  child: const _DestinationPin(),
                ),
              ),
            ],
          ),
        // OpenStreetMap's license requires visible credit.
        SimpleAttributionLayer(
          // Right side: the "center on me" button sits on the left in RTL.
          alignment: Alignment.bottomRight,
          // English credit text, so it is laid out left-to-right.
          builder: (context) => const Text(
            '© OpenStreetMap contributors',
            textDirection: TextDirection.ltr,
            style: TextStyle(fontSize: 11),
          ),
        ),
      ],
    );
  }
}

/// A navy pin with a flag: different in shape and color from the report
/// markers, so the destination is never confused with a parking spot.
class _DestinationPin extends StatelessWidget {
  const _DestinationPin();

  @override
  Widget build(BuildContext context) {
    return const Stack(
      alignment: Alignment.topCenter,
      children: [
        Icon(Icons.location_on, size: 48, color: AppColors.oceanDeep),
        Positioned(
          top: 9,
          child: Icon(Icons.flag, size: 18, color: Colors.white),
        ),
      ],
    );
  }
}
