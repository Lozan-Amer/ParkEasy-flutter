import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/parking_report.dart';
import '../map/map_settings.dart';

/// Thrown when the details could not be loaded (no network, server error,
/// or no answer in time). S-5 then shows "טען שוב" and no partial data.
class ReportDetailsException implements Exception {
  const ReportDetailsException(this.cause);

  final Object cause;

  @override
  String toString() => 'ReportDetailsException: $cause';
}

/// The reporter as shown in S-5: display name and score (FR-13).
class ReporterInfo {
  const ReporterInfo({required this.displayName, required this.score});

  /// Name to show; never an email address (NFR-7).
  final String displayName;

  /// Community score, or null when the reporter has no profile row.
  final int? score;

  /// Shown when there is no usable name.
  static const String fallbackName = 'נהג ParkEasy';

  /// Never shows something that looks like an email address (NFR-7).
  static String safeName(String? name) {
    final trimmed = name?.trim() ?? '';
    if (trimmed.isEmpty || trimmed.contains('@')) return fallbackName;
    return trimmed;
  }
}

/// Fresh details of one report.
class ReportDetails {
  const ReportDetails.active({required this.report, required this.reporter})
    : isActive = true;

  const ReportDetails.inactive()
    : report = null,
      reporter = null,
      isActive = false;

  /// False when the report was taken, cancelled, removed or expired.
  final bool isActive;
  final ParkingReport? report;
  final ReporterInfo? reporter;
}

/// Reads one report and its reporter from Supabase, for S-5 (FR-13).
///
/// Read-only. Whether the report is still active is decided by the SERVER
/// (status and `expires_at` against the database's time, NFR-11).
class ReportDetailsService {
  ReportDetailsService({this.client});

  final SupabaseClient? client;

  SupabaseClient get _supabase => client ?? Supabase.instance.client;

  Future<ReportDetails> fetch(String reportId) async {
    try {
      final row = await _supabase
          .from('parking_spots')
          .select(ParkingReport.selectColumns)
          .eq('id', reportId)
          .eq('status', ParkingReport.activeStatus)
          .gt('expires_at', 'now')
          .maybeSingle()
          .timeout(MapSettings.reportsRequestTimeout);
      if (row == null) return const ReportDetails.inactive();
      final report = ParkingReport.fromMap(row);

      final profile = await _supabase
          .from('profiles')
          .select('display_name, score')
          .eq('id', report.userId)
          .maybeSingle()
          .timeout(MapSettings.reportsRequestTimeout);

      return ReportDetails.active(
        report: report,
        reporter: ReporterInfo(
          displayName: ReporterInfo.safeName(
            profile?['display_name'] as String?,
          ),
          score: (profile?['score'] as num?)?.toInt(),
        ),
      );
    } catch (error) {
      // Network, server, timeout or a malformed row: never partial data.
      throw ReportDetailsException(error);
    }
  }

  /// Light check used while S-5 is open: is the report still active?
  Future<bool> isStillActive(String reportId) async {
    final row = await _supabase
        .from('parking_spots')
        .select('id')
        .eq('id', reportId)
        .eq('status', ParkingReport.activeStatus)
        .gt('expires_at', 'now')
        .maybeSingle()
        .timeout(MapSettings.reportsRequestTimeout);
    return row != null;
  }
}
