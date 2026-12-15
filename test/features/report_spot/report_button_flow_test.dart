import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:parkeasy_app/core/config/app_config.dart';
import 'package:parkeasy_app/core/theme/app_theme.dart';
import 'package:parkeasy_app/features/details/report_details_service.dart';
import 'package:parkeasy_app/features/home/home_screen.dart';
import 'package:parkeasy_app/features/map/location_service.dart';
import 'package:parkeasy_app/features/report_spot/report_spot_screen.dart';

import '../../helpers/fakes.dart';

// Widget tests of the connection point on the real main screen: the
// "דווח על חניה פנויה" button (FR-10, FR-5).

const _config = AppConfig(
  supabaseUrl: 'https://example.supabase.co',
  supabaseKey: 'public-key',
  devTestEmail: '',
  devTestPassword: '',
);

Future<void> _pumpHome(WidgetTester tester, LocationResult location) async {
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
        locationService: FakeLocationService([location]),
        reportsService: FakeReportsService(),
        geocodingService: FakeGeocodingService(),
        detailsService: FakeDetailsService(
          details: const ReportDetails.inactive(),
        ),
        navigationService: recordingNavigation([]),
        showMapTiles: false,
        serverClock: serverClockAt(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

bool _reportButtonEnabled(WidgetTester tester) {
  return tester
          .widget<FilledButton>(find.byKey(const Key('report-spot-button')))
          .onPressed !=
      null;
}

void main() {
  testWidgets('FR-5: without a location the report button is disabled', (
    tester,
  ) async {
    await _pumpHome(
      tester,
      const LocationResult.failure(LocationIssue.permissionDenied),
    );

    expect(find.text('דווח על חניה פנויה'), findsOneWidget);
    expect(_reportButtonEnabled(tester), isFalse);
  });

  testWidgets('FR-10: with a location the button opens S-4', (tester) async {
    await _pumpHome(
      tester,
      const LocationResult.success(LatLng(32.0, 34.8), 10),
    );

    expect(_reportButtonEnabled(tester), isTrue);
    await tester.tap(find.byKey(const Key('report-spot-button')));
    await tester.pumpAndSettle();

    expect(find.byType(ReportSpotScreen), findsOneWidget);
  });
}
