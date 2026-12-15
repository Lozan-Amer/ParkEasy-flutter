import 'dart:async';

import 'package:parkeasy_app/features/report_actions/report_actions_service.dart';
import 'package:parkeasy_app/models/parking_report.dart';

// Fake service for feature 6 ("נתפסה" and cancel). No network: every
// answer is prepared by the test.

/// The report-actions service with a fake database row: the logic of
/// `markTaken` and `cancelMyReport` runs for real.
class FakeReportActionsService extends ReportActionsService {
  FakeReportActionsService({
    this.userId = 'me',
    this.status = ParkingReport.activeStatus,
    this.serverAllowsTaken = true,
    this.failNetwork = false,
  });

  String? userId;

  /// The report's status "on the server".
  String? status;

  /// False imitates database rules that refuse the "taken" change.
  bool serverAllowsTaken;
  bool failNetwork;

  /// Set to make the server call wait (loading state, double taps).
  Completer<void>? pending;

  int markTakenCalls = 0;
  int cancelCalls = 0;

  @override
  String? get currentUserId => userId;

  @override
  Future<String?> fetchStatus(String reportId) async {
    if (failNetwork) throw TimeoutException('no network');
    return status;
  }

  @override
  Future<void> callMarkTaken(String reportId) async {
    markTakenCalls++;
    if (pending != null) await pending!.future;
    if (failNetwork) throw TimeoutException('no network');
    // Like the server function: changes only an active report.
    if (serverAllowsTaken && status == ParkingReport.activeStatus) {
      status = ReportActionsService.takenStatus;
    }
  }

  @override
  Future<int> updateToCancelled(String reportId, String userId) async {
    cancelCalls++;
    if (pending != null) await pending!.future;
    if (failNetwork) throw TimeoutException('no network');
    if (status != ParkingReport.activeStatus) return 0;
    status = ReportActionsService.cancelledStatus;
    return 1;
  }
}
