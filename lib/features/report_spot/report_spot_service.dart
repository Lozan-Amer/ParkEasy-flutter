import 'dart:async';

import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/time/server_clock.dart';
import '../../models/parking_report.dart';
import 'report_spot_rules.dart';
import 'report_spot_settings.dart';

/// Why a report could not be saved.
enum ReportSpotProblem {
  /// The location is not accurate enough (FR-12, parameter A).
  lowAccuracy,

  /// The driver already has an active report near this place (FR-12, R).
  duplicateNearby,

  /// No logged-in user.
  notLoggedIn,

  /// No network, server error or no answer in time.
  network,
}

/// Thrown by [ReportSpotService.createReport]. The screen shows a message
/// for each [problem] and keeps the driver's choices.
class ReportSpotException implements Exception {
  const ReportSpotException(this.problem);

  final ReportSpotProblem problem;

  @override
  String toString() => 'ReportSpotException: $problem';
}

/// Saves a new parking report in Supabase (table `parking_spots`).
/// Feature 5: FR-10 (report), FR-11 (validity), FR-12 (accuracy, duplicate).
class ReportSpotService {
  ReportSpotService({this.client, ServerClock? serverClock})
    : serverClock = serverClock ?? ServerClock.instance;

  /// Can be passed in tests; when null the app's Supabase client is used.
  final SupabaseClient? client;

  /// The server's time, for the expiry of the report (NFR-11).
  final ServerClock serverClock;

  SupabaseClient get _supabase => client ?? Supabase.instance.client;

  /// Id of the logged-in driver, or null.
  String? get currentUserId => _supabase.auth.currentUser?.id;

  /// The driver's own reports that are still active. The SERVER decides
  /// what is active ('now' is the database's time).
  Future<List<ParkingReport>> fetchMyActiveReports(String userId) async {
    final rows = await _supabase
        .from('parking_spots')
        .select(ParkingReport.selectColumns)
        .eq('user_id', userId)
        .eq('status', ParkingReport.activeStatus)
        .gt('expires_at', 'now')
        .timeout(ReportSpotSettings.requestTimeout);
    return rows.map(ParkingReport.fromMap).toList();
  }

  /// Inserts one row and returns it as the server saved it.
  Future<ParkingReport> insertReport(Map<String, dynamic> values) async {
    final row = await _supabase
        .from('parking_spots')
        .insert(values)
        .select(ParkingReport.selectColumns)
        .single()
        .timeout(ReportSpotSettings.requestTimeout);
    return ParkingReport.fromMap(row);
  }

  /// Checks the rules and saves a report at [position].
  ///
  /// Throws [ReportSpotException] when a rule is broken or saving failed.
  Future<ParkingReport> createReport({
    required LatLng position,
    required double? accuracyMeters,
    bool locationConfirmedByUser = false,
    required int departureMinutes,
    required PaymentType paymentType,
    String? note,
  }) async {
    final userId = currentUserId;
    if (userId == null) {
      throw const ReportSpotException(ReportSpotProblem.notLoggedIn);
    }
    // FR-12: an inaccurate position is accepted only when the driver
    // confirmed by hand that they are standing next to the spot (for
    // example in a browser on a computer, which has no GPS).
    if (!locationConfirmedByUser &&
        !ReportSpotRules.isAccurateEnough(accuracyMeters)) {
      throw const ReportSpotException(ReportSpotProblem.lowAccuracy);
    }

    try {
      final mine = await fetchMyActiveReports(userId);
      if (ReportSpotRules.hasActiveReportNearby(position, mine)) {
        throw const ReportSpotException(ReportSpotProblem.duplicateNearby);
      }

      // fetchMyActiveReports just talked to the server, so the server's
      // time is normally known here. If it is not, `expires_at` is left
      // out and the database sets its own default; the phone's clock is
      // never used (NFR-11).
      final serverNow = serverClock.now();
      return await insertReport({
        'user_id': userId,
        'latitude': position.latitude,
        'longitude': position.longitude,
        'payment_type': paymentType.dbValue,
        'duration_minutes': departureMinutes,
        'note': ReportSpotRules.cleanNote(note),
        if (serverNow != null)
          'expires_at': ReportSpotRules.expiresAt(
            serverNow: serverNow,
            departureMinutes: departureMinutes,
          ).toUtc().toIso8601String(),
      });
    } on ReportSpotException {
      rethrow;
    } catch (_) {
      throw const ReportSpotException(ReportSpotProblem.network);
    }
  }
}
