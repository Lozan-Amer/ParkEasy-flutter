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

// ON-DEVICE check: the emulator's clock is moved back ONE HOUR while this
// test runs (by adb, during the 25-second pause it announces). Same
// isolated data as clock_skew_test.dart: nothing is written anywhere.

const _url = String.fromEnvironment('SUPABASE_URL');

const _config = AppConfig(
  supabaseUrl: 'https://example.supabase.co',
  supabaseKey: 'public-key',
  devTestEmail: '',
  devTestPassword: '',
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('phone clock moved back 1 h during use', (tester) async {
    final clock = ServerClock();
    await tester.runAsync(
      () => ServerTimeHttpClient(clock).get(Uri.parse('$_url/rest/v1/')),
    );
    final server = clock.now()!;
    final longLived = makeReport(
      id: 'long',
      now: server,
      expiresIn: const Duration(minutes: 20),
      createdAgo: const Duration(minutes: 5),
    );
    final shortLived = makeReport(
      id: 'short',
      latitude: 32.702,
      now: server,
      expiresIn: const Duration(seconds: 50),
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
            const LocationResult.success(LatLng(32.7, 35.5), 12),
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

    final search = GeocodingService();
    final first = await tester.runAsync(() => search.search('Haifa'));
    expect(first, isNotEmpty);
    debugPrint('RESULT phone before: ${DateTime.now().toUtc()}');
    debugPrint('RESULT CHANGE THE CLOCK NOW');
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 25)),
    );
    debugPrint('RESULT phone after: ${DateTime.now().toUtc()}');

    final watch = Stopwatch()..start();
    final second = await tester.runAsync(() => search.search('Akko'));
    debugPrint(
      'RESULT search after the change: ${second!.length} results in '
      '${watch.elapsedMilliseconds} ms',
    );
    expect(second, isNotEmpty);
    expect(watch.elapsed, lessThan(const Duration(seconds: 12)));

    // 50-second report: gone by the server's time, although the phone's
    // clock now says it has almost an hour left.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 40)),
    );
    await tester.pump();
    expect(find.byType(ReportMarker), findsOneWidget);
    expect(find.text('חניה פנויה אחת'), findsOneWidget);
    expect(find.textContaining('דווח לפני 6 דקות'), findsOneWidget);
    debugPrint('RESULT after expiry: 1 marker, age "דווח לפני 6 דקות"');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
