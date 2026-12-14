import 'dart:async';
import 'dart:collection';

import 'package:latlong2/latlong.dart';
import 'package:parkeasy_app/core/time/server_clock.dart';
import 'package:parkeasy_app/features/details/report_details_service.dart';
import 'package:parkeasy_app/features/map/location_service.dart';
import 'package:parkeasy_app/features/navigation/navigation_service.dart';
import 'package:parkeasy_app/features/reports/reports_service.dart';
import 'package:parkeasy_app/features/search/geocoding_service.dart';
import 'package:parkeasy_app/features/search/place_result.dart';

/// A location service that returns prepared answers, one per call.
/// No GPS and no permission dialogs: every state can be tested.
class FakeLocationService extends LocationService {
  FakeLocationService(List<LocationResult> results)
    : _results = Queue.of(results);

  final Queue<LocationResult> _results;
  final StreamController<LatLng> positions = StreamController<LatLng>();

  int getLocationCalls = 0;
  int openAppSettingsCalls = 0;
  int openLocationSettingsCalls = 0;

  /// Set to make getCurrentLocation wait (to test the "locating" state).
  Completer<LocationResult>? pending;

  @override
  Future<LocationResult> getCurrentLocation({bool askPermission = true}) {
    getLocationCalls++;
    if (pending != null) return pending!.future;
    // The last answer repeats if the test asks more times than prepared.
    final result = _results.length > 1
        ? _results.removeFirst()
        : _results.first;
    return Future.value(result);
  }

  @override
  Stream<LatLng> watchPosition() => positions.stream;

  @override
  Future<void> openAppSettings() async => openAppSettingsCalls++;

  @override
  Future<void> openLocationSettings() async => openLocationSettingsCalls++;
}

/// A reports service that returns prepared reports or fails on demand.
class FakeReportsService extends ReportsService {
  FakeReportsService({this.reports = const [], this.fail = false});

  List<NearbyReport> reports;
  bool fail;
  int calls = 0;
  LatLng? lastCenter;
  double? lastRadius;

  @override
  Future<List<NearbyReport>> fetchActiveReportsNear(
    LatLng center,
    double radiusMeters,
  ) async {
    calls++;
    lastCenter = center;
    lastRadius = radiusMeters;
    if (fail) throw const ReportsLoadException('no network');
    return reports;
  }
}

/// A search service with prepared answers: results, "not found" or failure.
class FakeGeocodingService extends GeocodingService {
  FakeGeocodingService({this.results = const [], this.fail = false});

  List<PlaceResult> results;
  bool fail;
  final List<String> queries = [];

  /// Set to make search wait (to test the "searching" state).
  Completer<List<PlaceResult>>? pending;

  @override
  Future<List<PlaceResult>> search(String query) async {
    queries.add(query);
    if (pending != null) return pending!.future;
    if (fail) throw const SearchUnavailableException('no network');
    return results;
  }
}

/// A details service with prepared answers for S-5.
class FakeDetailsService extends ReportDetailsService {
  FakeDetailsService({
    this.details,
    this.fail = false,
    this.stillActive = true,
  });

  ReportDetails? details;
  bool fail;
  bool stillActive;
  int fetchCalls = 0;
  int checkCalls = 0;

  @override
  Future<ReportDetails> fetch(String reportId) async {
    fetchCalls++;
    if (fail) throw const ReportDetailsException('no network');
    return details!;
  }

  @override
  Future<bool> isStillActive(String reportId) async {
    checkCalls++;
    return stillActive;
  }
}

/// A navigation service that records the links instead of opening apps.
/// [installed] decides which links "open".
NavigationService recordingNavigation(
  List<Uri> opened, {
  bool Function(Uri uri)? installed,
}) => NavigationService(
  launcher: (uri) async {
    final ok = installed?.call(uri) ?? true;
    if (ok) opened.add(uri);
    return ok;
  },
);

/// A server clock set to [at] (default: the test machine's time, since the
/// test reports are made relative to it), as after a Supabase response.
ServerClock serverClockAt([DateTime? at]) =>
    ServerClock()..record(at ?? DateTime.now());
