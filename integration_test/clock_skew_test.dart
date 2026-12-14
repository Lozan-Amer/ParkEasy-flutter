import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:parkeasy_app/core/config/app_config.dart';
import 'package:parkeasy_app/core/theme/app_theme.dart';
import 'package:parkeasy_app/core/time/server_clock.dart';
import 'package:parkeasy_app/features/home/home_screen.dart';
import 'package:parkeasy_app/features/map/location_service.dart';
import 'package:parkeasy_app/features/map/widgets/report_marker.dart';
import 'package:parkeasy_app/features/reports/reports_service.dart';
import 'package:parkeasy_app/features/search/geocoding_service.dart';
import 'package:parkeasy_app/models/parking_report.dart';

import '../test/helpers/fakes.dart';
import '../test/helpers/test_data.dart';

// ON-DEVICE check of NFR-11 / feature 1 AC-13 and of the feature 2 search
// limit, run on the emulator while ITS clock is set wrong on purpose.
//
// Isolated data: the parking reports exist only inside this test (a fake
// reports service). Nothing is written to the database. The only network
// calls are one request to the Supabase address (its answer, even "401",
// carries the server's time) and two real searches.
//
// Run: flutter test integration_test/clock_skew_test.dart
//        -d emulator-5554 --dart-define-from-file=release.env

const _url = String.fromEnvironment('SUPABASE_URL');

const _config = AppConfig(
  supabaseUrl: 'https://example.supabase.co',
  supabaseKey: 'public-key',
  devTestEmail: '',
  devTestPassword: '',
);

const _here = LatLng(32.7, 35.5);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('AC-13 on the device: wrong phone clock, server time decides', (
    tester,
  ) async {
    final clock = ServerClock();
    await tester.runAsync(
      () => ServerTimeHttpClient(clock).get(Uri.parse('$_url/rest/v1/')),
    );
    expect(clock.isKnown, isTrue, reason: 'server time received');
    final server = clock.now()!;
    final skew = DateTime.now().toUtc().difference(server);
    debugPrint('RESULT phone clock minus server time: ${skew.inMinutes} min');

    // Valid for 20 more minutes by the server; expired by a phone that is
    // more than 20 minutes ahead.
    final longLived = makeReport(
      id: 'long',
      now: server,
      expiresIn: const Duration(minutes: 20),
      createdAgo: const Duration(minutes: 5),
      departureMinutes: 15,
    );
    // Expires 40 s from now by the server; valid for hours by a phone that
    // is behind.
    final shortLived = makeReport(
      id: 'short',
      latitude: 32.702,
      now: server,
      expiresIn: const Duration(seconds: 40),
      paymentType: PaymentType.metered,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('he'),
        supportedLocales: const [Locale('he')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: HomeScreen(
          config: _config,
          locationService: FakeLocationService([
            const LocationResult.success(_here, 12),
          ]),
          reportsService: FakeReportsService(
            reports: [
              NearbyReport(report: longLived, distanceMeters: 100),
              NearbyReport(report: shortLived, distanceMeters: 250),
            ],
          ),
          detailsService: FakeDetailsService(),
          navigationService: recordingNavigation([]),
          showMapTiles: false,
          serverClock: clock,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byType(ReportMarker), findsNWidgets(2));
    expect(find.text('2 חניות פנויות'), findsOneWidget);
    expect(find.textContaining('דווח לפני 5 דקות'), findsOneWidget);
    debugPrint('RESULT start: 2 markers, "2 חניות פנויות", age by server');

    // Real time passes on the device: the 40-second report must go at the
    // first 30-second check after its expiry (by the server's time).
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 65)),
    );
    await tester.pump();
    expect(find.byType(ReportMarker), findsOneWidget);
    expect(find.text('חניה פנויה אחת'), findsOneWidget);
    debugPrint('RESULT after 65 s: 1 marker, "חניה פנויה אחת"');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('search on the device: 2 real searches, no freeze', (
    tester,
  ) async {
    final service = GeocodingService();
    final watch = Stopwatch()..start();
    final first = await tester.runAsync(() => service.search('Haifa'));
    final firstTime = watch.elapsed;
    watch.reset();
    final second = await tester.runAsync(() => service.search('Akko'));
    final secondTime = watch.elapsed;
    debugPrint(
      'RESULT search 1: ${first!.length} results in '
      '${firstTime.inMilliseconds} ms; search 2: ${second!.length} results '
      'in ${secondTime.inMilliseconds} ms',
    );
    expect(first, isNotEmpty);
    expect(second, isNotEmpty);
    // The second one waits for the 1-second rule, never longer.
    expect(secondTime, lessThan(const Duration(seconds: 12)));
  });
}
