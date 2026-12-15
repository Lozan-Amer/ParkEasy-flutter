import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/parking_report.dart';

/// What happened after "נתפסה" or "בטל דיווח".
enum ReportActionOutcome {
  /// The action was saved; the report is no longer active.
  done,

  /// The report was already taken, cancelled or expired (for example,
  /// another driver pressed first). Nothing was changed.
  alreadyInactive,

  /// The server did not allow the change (database permissions).
  notAllowed,
}

/// Thrown when the server could not be reached (no network, server error
/// or no answer in time). The buttons then show a "try again" message.
class ReportActionException implements Exception {
  const ReportActionException(this.cause);

  final Object cause;

  @override
  String toString() => 'ReportActionException: $cause';
}

/// Changes the state of a report in Supabase (table `parking_spots`).
/// Feature 6: FR-15 ("נתפסה") and FR-26 (cancel my report).
class ReportActionsService {
  ReportActionsService({this.client});

  /// Status written when the reporter cancels (PRD state "בוטל").
  static const String cancelledStatus = 'cancelled';

  /// Status the prototype's server function writes for "נתפסה".
  static const String takenStatus = 'taken';

  static const Duration requestTimeout = Duration(seconds: 12);

  /// Can be passed in tests; when null the app's Supabase client is used.
  final SupabaseClient? client;

  SupabaseClient get _supabase => client ?? Supabase.instance.client;

  /// Id of the logged-in driver, or null. Also null when Supabase was
  /// not started (widget tests of other features).
  String? get currentUserId {
    try {
      return _supabase.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  /// FR-26: only the reporter may cancel a report.
  bool canCancel(ParkingReport report) {
    final userId = currentUserId;
    return userId != null && report.userId == userId;
  }

  /// Calls the prototype's server function. It changes the report only
  /// while it is still 'available', so when two drivers press at the same
  /// time only the first one changes it (FR-15).
  Future<void> callMarkTaken(String reportId) async {
    await _supabase
        .rpc('mark_spot_taken', params: {'_spot_id': reportId})
        .timeout(requestTimeout);
  }

  /// The report's current status on the server, or null if it is gone.
  Future<String?> fetchStatus(String reportId) async {
    final row = await _supabase
        .from('parking_spots')
        .select('status')
        .eq('id', reportId)
        .maybeSingle()
        .timeout(requestTimeout);
    return row?['status'] as String?;
  }

  /// Sets the report to 'cancelled', only if it belongs to [userId] and
  /// is still active. Returns how many rows changed (0 or 1).
  Future<int> updateToCancelled(String reportId, String userId) async {
    final rows = await _supabase
        .from('parking_spots')
        .update({'status': cancelledStatus})
        .eq('id', reportId)
        .eq('user_id', userId)
        .eq('status', ParkingReport.activeStatus)
        .select('id')
        .timeout(requestTimeout);
    return rows.length;
  }

  /// FR-15: marks the spot as taken. Any logged-in driver can do it.
  ///
  /// The status is read back from the server, so the driver gets a true
  /// answer: saved, already inactive, or not allowed.
  Future<ReportActionOutcome> markTaken(ParkingReport report) async {
    try {
      final before = await fetchStatus(report.id);
      if (before != ParkingReport.activeStatus) {
        return ReportActionOutcome.alreadyInactive;
      }
      await callMarkTaken(report.id);
      final after = await fetchStatus(report.id);
      if (after == ParkingReport.activeStatus) {
        return ReportActionOutcome.notAllowed;
      }
      return ReportActionOutcome.done;
    } catch (error) {
      throw ReportActionException(error);
    }
  }

  /// FR-26: cancels the driver's own active report.
  Future<ReportActionOutcome> cancelMyReport(ParkingReport report) async {
    final userId = currentUserId;
    if (userId == null || report.userId != userId) {
      return ReportActionOutcome.notAllowed;
    }
    try {
      final changed = await updateToCancelled(report.id, userId);
      return changed > 0
          ? ReportActionOutcome.done
          : ReportActionOutcome.alreadyInactive;
    } catch (error) {
      throw ReportActionException(error);
    }
  }
}
