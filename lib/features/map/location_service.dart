import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'map_settings.dart';

/// Why the app has no location (FR-5). Each reason gets its own message
/// and its own action on the screen.
enum LocationIssue {
  /// Location services (GPS) are turned off on the device.
  serviceDisabled,

  /// The driver refused the permission, and the app may ask again.
  permissionDenied,

  /// The driver refused permanently; only the device settings can change it.
  permissionDeniedForever,

  /// Permission was given, but no position arrived in time.
  timeout,
}

/// The answer of [LocationService.getCurrentLocation]:
/// either a position, or the reason there is none.
class LocationResult {
  const LocationResult.success(LatLng this.position, this.accuracyMeters)
    : issue = null;

  const LocationResult.failure(LocationIssue this.issue)
    : position = null,
      accuracyMeters = null;

  final LatLng? position;
  final double? accuracyMeters;
  final LocationIssue? issue;

  bool get hasPosition => position != null;
}

/// Everything the app needs from the device's location, in one class.
///
/// The screens never call the `geolocator` package directly. This keeps the
/// screens simple and lets the tests replace this class with a fake one.
class LocationService {
  /// Checks the services and the permission, asks for permission if needed,
  /// and returns the current position or the reason it is missing.
  ///
  /// [askPermission] is false when the app only re-checks quietly (after
  /// returning from the settings), so the permission dialog never pops up
  /// again by itself.
  Future<LocationResult> getCurrentLocation({bool askPermission = true}) async {
    final servicesOn = await Geolocator.isLocationServiceEnabled();
    if (!servicesOn) {
      return const LocationResult.failure(LocationIssue.serviceDisabled);
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied && askPermission) {
      // Shows the system permission dialog.
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      return const LocationResult.failure(LocationIssue.permissionDenied);
    }
    if (permission == LocationPermission.deniedForever) {
      return const LocationResult.failure(
        LocationIssue.permissionDeniedForever,
      );
    }

    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: _settings(timeLimit: MapSettings.locationTimeout),
      );
      return LocationResult.success(
        LatLng(position.latitude, position.longitude),
        position.accuracy,
      );
    } on TimeoutException {
      return const LocationResult.failure(LocationIssue.timeout);
    } on LocationServiceDisabledException {
      return const LocationResult.failure(LocationIssue.serviceDisabled);
    }
  }

  /// High-accuracy location settings.
  ///
  /// On Android the app asks Android's own location manager, not Google
  /// Play services. Through Play services, a phone with Wi-Fi turned off
  /// shows Google's "Location Accuracy" dialog on EVERY location request,
  /// and after "No thanks" it opens again at once, so the driver cannot
  /// reach the map. Android's location manager gives the same GPS
  /// position without that dialog.
  static LocationSettings _settings({
    Duration? timeLimit,
    int distanceFilter = 0,
  }) {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: distanceFilter,
        timeLimit: timeLimit,
        forceLocationManager: true,
      );
    }
    return LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: distanceFilter,
      timeLimit: timeLimit,
    );
  }

  /// Position updates while the screen is open (not in the background).
  /// A new value arrives after the driver moves at least 10 meters.
  Stream<LatLng> watchPosition() {
    return Geolocator.getPositionStream(
      locationSettings: _settings(distanceFilter: 10),
    ).map((position) => LatLng(position.latitude, position.longitude));
  }

  /// Opens this app's page in the device settings (permissions).
  Future<void> openAppSettings() => Geolocator.openAppSettings();

  /// Opens the device's location settings (to turn GPS on).
  Future<void> openLocationSettings() => Geolocator.openLocationSettings();
}
