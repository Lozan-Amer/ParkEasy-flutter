import 'dart:async';

import 'package:parkeasy_app/features/report_spot/report_spot_service.dart';
import 'package:parkeasy_app/models/parking_report.dart';

import 'test_data.dart';

// Fake service for feature 5 (report a free spot). No network: every
// answer is prepared by the test.

/// The report-saving service with a fake database: the rules in
/// `createReport` run for real, only the two server calls are replaced.
class FakeReportSpotService extends ReportSpotService {
  FakeReportSpotService({
    this.userId = 'me',
    this.myActiveReports = const [],
    this.failNetwork = false,
    super.serverClock,
  });

  String? userId;
  List<ParkingReport> myActiveReports;
  bool failNetwork;

  /// Set to make saving wait (to test the loading state and double taps).
  Completer<void>? pending;

  final List<Map<String, dynamic>> inserted = [];

  @override
  String? get currentUserId => userId;

  @override
  Future<List<ParkingReport>> fetchMyActiveReports(String userId) async {
    if (failNetwork) throw TimeoutException('no network');
    return myActiveReports;
  }

  @override
  Future<ParkingReport> insertReport(Map<String, dynamic> values) async {
    inserted.add(values);
    if (pending != null) await pending!.future;
    if (failNetwork) throw TimeoutException('no network');
    return makeReport(id: 'new', userId: values['user_id'] as String);
  }
}
