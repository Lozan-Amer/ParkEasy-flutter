import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:parkeasy_app/core/config/app_config.dart';
import 'package:parkeasy_app/core/theme/app_theme.dart';
import 'package:parkeasy_app/features/auth/logout_button.dart';
import 'package:parkeasy_app/features/details/report_details_service.dart';
import 'package:parkeasy_app/features/home/home_screen.dart';
import 'package:parkeasy_app/features/map/location_service.dart';

import '../../helpers/fakes.dart';

// Widget test of the connection point on the real main screen: the
// logout button in the app bar (FR-3).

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

void main() {
  testWidgets('FR-3: the main screen has the logout button', (tester) async {
    await _pumpHome(
      tester,
      const LocationResult.success(LatLng(32.0, 34.8), 10),
    );

    expect(find.byType(LogoutButton), findsOneWidget);
  });
}
