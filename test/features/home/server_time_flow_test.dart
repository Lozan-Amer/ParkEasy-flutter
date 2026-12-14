import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:parkeasy_app/core/config/app_config.dart';
import 'package:parkeasy_app/core/theme/app_theme.dart';
import 'package:parkeasy_app/core/time/server_clock.dart';
import 'package:parkeasy_app/features/details/report_details_service.dart';
import 'package:parkeasy_app/features/details/report_details_sheet.dart';
import 'package:parkeasy_app/features/home/home_screen.dart';
import 'package:parkeasy_app/features/map/location_service.dart';
import 'package:parkeasy_app/features/map/widgets/report_marker.dart';
import 'package:parkeasy_app/features/reports/reports_service.dart';
import 'package:parkeasy_app/models/parking_report.dart';

import '../../helpers/fakes.dart';
import '../../helpers/test_data.dart';

// Widget tests of NFR-11 / feature 1 AC-13 on the real screens: the map,
// the counter, the list (feature 3) and S-5 decide expiry by the SERVER's
// time, also when the phone's clock is hours ahead or behind, and when
// time passes while the screen is open.

const _config = AppConfig(
  supabaseUrl: 'https://example.supabase.co',
  supabaseKey: 'public-key',
  devTestEmail: '',
  devTestPassword: '',
);

const _here = LatLng(32.7, 35.5);

/// A monotonic timer the test moves by hand.
class _FakeTimer {
  Duration elapsed = Duration.zero;
  Duration call() => elapsed;
}

/// The server's time when its clock differs from the phone's by [skew]:
/// positive = the phone is AHEAD of the server.
DateTime _serverTimeWithPhone(Duration skew) =>
    DateTime.now().toUtc().subtract(skew);

Widget _app(Widget home) => MaterialApp(
  theme: AppTheme.light(),
  locale: const Locale('he'),
  supportedLocales: const [Locale('he')],
  localizationsDelegates: const [
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  home: home,
);

Future<void> _pumpHome(
  WidgetTester tester,
  FakeReportsService reports,
  ServerClock clock,
) async {
  await tester.pumpWidget(
    _app(
      HomeScreen(
        config: _config,
        locationService: FakeLocationService([
          const LocationResult.success(_here, 12),
        ]),
        reportsService: reports,
        detailsService: FakeDetailsService(),
        navigationService: recordingNavigation([]),
        showMapTiles: false,
        serverClock: clock,
      ),
    ),
  );
  await tester.pump(); // location answer
  await tester.pump(); // reports answer
}

Future<void> _unmount(WidgetTester tester) =>
    tester.pumpWidget(const SizedBox.shrink());

NearbyReport _nearby(ParkingReport report) =>
    NearbyReport(report: report, distanceMeters: 120);

void main() {
  testWidgets('phone 2 h AHEAD: a valid report stays, with the server age', (
    tester,
  ) async {
    final server = _serverTimeWithPhone(const Duration(hours: 2));
    // By the phone's clock this report expired 1 h 40 min ago.
    final report = makeReport(
      now: server,
      expiresIn: const Duration(minutes: 20),
      createdAgo: const Duration(minutes: 5),
      departureMinutes: 15,
    );
    final timer = _FakeTimer();
    final clock = ServerClock(elapsed: timer.call)..record(server);
    await _pumpHome(
      tester,
      FakeReportsService(reports: [_nearby(report)]),
      clock,
    );

    expect(find.byType(ReportMarker), findsOneWidget);
    expect(find.text('חניה פנויה אחת'), findsOneWidget);
    expect(find.textContaining('דווח לפני 5 דקות'), findsOneWidget);

    // 30 s later (the expiry check): still there.
    timer.elapsed = const Duration(seconds: 30);
    await tester.pump(const Duration(seconds: 30));
    expect(find.byType(ReportMarker), findsOneWidget);
    await _unmount(tester);
  });

  testWidgets('phone 2 h BEHIND: the report goes when the SERVER says so', (
    tester,
  ) async {
    final server = _serverTimeWithPhone(const Duration(hours: -2));
    // By the phone's clock this report is valid for another 2 hours.
    final report = makeReport(
      now: server,
      expiresIn: const Duration(seconds: 45),
    );
    final timer = _FakeTimer();
    final clock = ServerClock(elapsed: timer.call)..record(server);
    final reports = FakeReportsService(reports: [_nearby(report)]);
    await _pumpHome(tester, reports, clock);
    expect(find.text('חניה פנויה אחת'), findsOneWidget);

    // First check, 30 s: 15 s left on the server's clock.
    timer.elapsed = const Duration(seconds: 30);
    await tester.pump(const Duration(seconds: 30));
    expect(find.byType(ReportMarker), findsOneWidget);

    // Second check, 60 s: expired on the server's clock.
    timer.elapsed = const Duration(seconds: 60);
    await tester.pump(const Duration(seconds: 30));
    expect(find.byType(ReportMarker), findsNothing);
    expect(find.text('אין כרגע חניות פנויות ברדיוס 2 ק״מ'), findsOneWidget);
    expect(reports.calls, 1, reason: 'decided without asking the server');
    await _unmount(tester);
  });

  testWidgets('phone clock changed during use: the display does not move', (
    tester,
  ) async {
    // The server time is renewed by an answer in the middle of the use,
    // as after any Supabase request. A change of the phone's clock has
    // no way in: only server answers and the monotonic timer count.
    final server = _serverTimeWithPhone(Duration.zero);
    final report = makeReport(
      now: server,
      expiresIn: const Duration(minutes: 5),
      createdAgo: const Duration(minutes: 2),
      departureMinutes: 10,
    );
    final timer = _FakeTimer();
    final clock = ServerClock(elapsed: timer.call)..record(server);
    await _pumpHome(
      tester,
      FakeReportsService(reports: [_nearby(report)]),
      clock,
    );
    expect(find.textContaining('דווח לפני 2 דקות'), findsOneWidget);

    // The user moves the phone's clock 3 hours forward; 60 s really pass.
    timer.elapsed = const Duration(seconds: 60);
    await tester.pump(const Duration(seconds: 30));
    await tester.pump(const Duration(seconds: 30));
    expect(find.byType(ReportMarker), findsOneWidget);
    expect(find.textContaining('דווח לפני 3 דקות'), findsOneWidget);
    await _unmount(tester);
  });

  testWidgets('no server time: nothing judged by the phone, server asked', (
    tester,
  ) async {
    // The answer had no Date header. By the phone's clock this report
    // expired an hour ago, but the server returned it as active.
    final report = makeReport(expiresIn: const Duration(hours: -1));
    final reports = FakeReportsService(reports: [_nearby(report)]);
    await _pumpHome(tester, reports, ServerClock(elapsed: _FakeTimer().call));

    expect(find.byType(ReportMarker), findsOneWidget);
    expect(find.textContaining('זמן פינוי צפוי'), findsOneWidget);
    expect(find.textContaining('דווח לפני'), findsNothing);

    // At the 30 s check the server is asked again (its own clock filters).
    reports.reports = [];
    await tester.pump(const Duration(seconds: 30));
    await tester.pump();
    expect(reports.calls, 2);
    expect(find.byType(ReportMarker), findsNothing);
    await _unmount(tester);
  });

  testWidgets('S-5, phone 2 h BEHIND: "כבר אינו פעיל" by the server time', (
    tester,
  ) async {
    final server = _serverTimeWithPhone(const Duration(hours: -2));
    final report = makeReport(
      now: server,
      expiresIn: const Duration(seconds: 45),
      createdAgo: const Duration(minutes: 4),
    );
    final details = FakeDetailsService(
      details: ReportDetails.active(
        report: report,
        reporter: const ReporterInfo(displayName: 'דנה', score: 5),
      ),
    );
    final timer = _FakeTimer();
    final clock = ServerClock(elapsed: timer.call)..record(server);
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showReportDetails(
                context,
                reportId: report.id,
                detailsService: details,
                navigationService: recordingNavigation([]),
                serverClock: clock,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('דווח לפני 4 דקות'), findsOneWidget);

    timer.elapsed = const Duration(seconds: 30);
    await tester.pump(const Duration(seconds: 30));
    await tester.pump();
    expect(find.text('הדיווח כבר אינו פעיל'), findsNothing);
    expect(details.checkCalls, 1); // still active: the server confirms

    timer.elapsed = const Duration(seconds: 60);
    await tester.pump(const Duration(seconds: 30));
    await tester.pump();
    expect(find.text('הדיווח כבר אינו פעיל'), findsOneWidget);
    expect(details.checkCalls, 1, reason: 'expired by the server time');
  });
}
