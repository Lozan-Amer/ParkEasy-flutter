import 'package:latlong2/latlong.dart';

/// Fixed values of the map feature, in one place so they are easy to find,
/// explain and change (and match the numbers written in the feature PRD).
class MapSettings {
  MapSettings._();

  /// Reports are shown inside this radius around the reference point
  /// (the driver's location). Feature 2 lets the driver change it.
  static const double defaultRadiusMeters = 2000;

  /// How long to wait for a GPS fix before showing "no location" (US-2).
  static const Duration locationTimeout = Duration(seconds: 15);

  /// Reload reports when the driver has moved this far from the point
  /// where they were last loaded.
  static const double reloadAfterMovingMeters = 300;

  /// How often the screen re-checks expiry times, so an expired report
  /// disappears from the map even without new data (FR-11 display rule).
  static const Duration expiryRecheckInterval = Duration(seconds: 30);

  /// Maximum time to wait for the server when loading reports.
  static const Duration reportsRequestTimeout = Duration(seconds: 12);

  /// Zoom level when the map is centered on the driver (street level).
  static const double streetZoom = 15.5;

  /// Neutral overview of Israel, used only while there is no location.
  /// It is never shown as if it were the driver's position (US-2).
  static final LatLng israelOverviewCenter = const LatLng(31.45, 34.95);
  static const double israelOverviewZoom = 7.2;

  /// OpenStreetMap tiles (same map as the prototype; no API key needed).
  static const String tileUrlTemplate =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  /// Identifies the app to the tile server, as OpenStreetMap's policy asks.
  static const String tileUserAgentPackage = 'com.parkeasy.parkeasy_app';
}
