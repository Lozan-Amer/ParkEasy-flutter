import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:parkeasy_app/core/config/app_config.dart';
import 'package:parkeasy_app/core/theme/app_theme.dart';
import 'package:parkeasy_app/features/home/home_screen.dart';
import 'package:parkeasy_app/features/map/location_service.dart';
import 'package:parkeasy_app/features/map/widgets/parking_map_view.dart';
import 'package:parkeasy_app/features/map/widgets/report_marker.dart';
import 'package:parkeasy_app/features/reports/reports_service.dart';
import 'package:parkeasy_app/features/search/destination_search_screen.dart';
import 'package:parkeasy_app/features/search/place_result.dart';
import 'package:parkeasy_app/features/search/widgets/destination_bar.dart';

import '../../helpers/fakes.dart';
import '../../helpers/test_data.dart';

// Widget tests of feature 2 on the real main screen (S-2 + S-3):
// choosing a destination, the reports around it, clearing it, and search
// without location permission (FR-6, FR-5, US-3).

const _config = AppConfig(
  supabaseUrl: 'https://example.supabase.co',
  supabaseKey: 'public-key',
  devTestEmail: '',
  devTestPassword: '',
);

const _here = LatLng(32.7, 35.5);
const _destination = PlaceResult(
  title: 'הרצל 10',
  subtitle: 'חיפה',
  position: LatLng(32.815, 34.999),
);

// The report stands [meters] north of the destination.
NearbyReport _near(String id, double meters) => NearbyReport(
  report: makeReport(
    id: id,
    latitude: 32.815 + meters / 111195,
    longitude: 34.999,
  ),
  distanceMeters: meters,
);

Future<void> _pumpHome(
  WidgetTester tester, {
  required FakeLocationService location,
  required FakeReportsService reports,
  required FakeGeocodingService search,
  double textScale = 1,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      locale: const Locale('he'),
      supportedLocales: const [Locale('he')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: HomeScreen(
        config: _config,
        locationService: location,
        reportsService: reports,
        geocodingService: search,
        showMapTiles: false,
        serverClock: serverClockAt(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

/// Opens S-3 from the search field, searches and chooses the first result.
Future<void> _chooseDestination(WidgetTester tester, {String? radius}) async {
  await tester.tap(find.byKey(DestinationBar.openSearchKey));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.byKey(DestinationSearchScreen.queryFieldKey),
    'הרצל 10 חיפה',
  );
  await tester.tap(find.byKey(DestinationSearchScreen.searchButtonKey));
  await tester.pumpAndSettle();
  if (radius != null) {
    await tester.ensureVisible(find.text(radius));
    await tester.pumpAndSettle();
    await tester.tap(find.text(radius));
    await tester.pump();
  }
  await tester.ensureVisible(find.text('חיפה').last);
  await tester.pumpAndSettle();
  await tester.tap(find.text('חיפה').last);
  await tester.pumpAndSettle();
}

Future<void> _unmount(WidgetTester tester) =>
    tester.pumpWidget(const SizedBox.shrink());

void main() {
  testWidgets('choosing a destination: marker, reports around it, counter', (
    tester,
  ) async {
    final location = FakeLocationService([
      const LocationResult.success(_here, 10),
    ]);
    final reports = FakeReportsService(reports: []);
    await _pumpHome(
      tester,
      location: location,
      reports: reports,
      search: FakeGeocodingService(results: [_destination]),
    );
    expect(find.text('לאן נוסעים? חפשו יעד'), findsOneWidget);
    expect(reports.lastCenter, _here);

    reports.reports = [_near('a', 120), _near('b', 900)];
    await _chooseDestination(tester);

    expect(reports.lastCenter, _destination.position);
    expect(reports.lastRadius, 2000);
    expect(find.byKey(ParkingMapView.destinationMarkerKey), findsOneWidget);
    expect(find.byType(ReportMarker), findsNWidgets(2));
    expect(find.text('2 חניות פנויות ליד היעד'), findsOneWidget);
    expect(find.text('הרצל 10'), findsOneWidget); // the destination bar
    // The driver can still center the map on themself.
    expect(find.byTooltip('מרכז את המפה על המיקום שלי'), findsOneWidget);

    await _unmount(tester);
  });

  testWidgets('with a destination, moving the driver does not reload', (
    tester,
  ) async {
    final location = FakeLocationService([
      const LocationResult.success(_here, 10),
    ]);
    final reports = FakeReportsService(reports: [_near('a', 120)]);
    await _pumpHome(
      tester,
      location: location,
      reports: reports,
      search: FakeGeocodingService(results: [_destination]),
    );
    await _chooseDestination(tester);
    final callsBefore = reports.calls;

    location.positions.add(const LatLng(32.71, 35.51)); // about 1.4 km away
    await tester.pump();
    expect(reports.calls, callsBefore);
    expect(reports.lastCenter, _destination.position);

    await _unmount(tester);
  });

  testWidgets('no reports near the destination: message and a larger radius', (
    tester,
  ) async {
    final reports = FakeReportsService(reports: []);
    await _pumpHome(
      tester,
      location: FakeLocationService([const LocationResult.success(_here, 10)]),
      reports: reports,
      search: FakeGeocodingService(results: [_destination]),
    );
    await _chooseDestination(tester);

    expect(find.text('אין כרגע דיווחים פעילים ליד היעד'), findsOneWidget);
    expect(find.byType(ReportMarker), findsNothing);
    expect(find.text('הגדל רדיוס ל־5 ק״מ'), findsOneWidget);

    reports.reports = [_near('far', 4200)];
    await tester.tap(find.text('הגדל רדיוס ל־5 ק״מ'));
    await tester.pumpAndSettle();
    expect(reports.lastRadius, 5000);
    expect(find.text('חניה פנויה אחת ליד היעד'), findsOneWidget);

    // At the largest radius there is no "enlarge" button.
    reports.reports = [];
    await _chooseDestination(tester, radius: '5 ק״מ');
    expect(find.text('אין כרגע דיווחים פעילים ליד היעד'), findsOneWidget);
    expect(find.textContaining('הגדל רדיוס'), findsNothing);

    await _unmount(tester);
  });

  testWidgets('after clearing, the next search starts again at 2 km', (
    tester,
  ) async {
    final reports = FakeReportsService(reports: []);
    await _pumpHome(
      tester,
      location: FakeLocationService([const LocationResult.success(_here, 10)]),
      reports: reports,
      search: FakeGeocodingService(results: [_destination]),
    );
    await _chooseDestination(tester);
    await tester.tap(find.text('הגדל רדיוס ל־5 ק״מ'));
    await tester.pumpAndSettle();
    expect(reports.lastRadius, 5000);

    await tester.tap(find.byKey(DestinationBar.clearKey));
    await tester.pumpAndSettle();
    await _chooseDestination(tester);
    expect(reports.lastRadius, 2000);

    await _unmount(tester);
  });

  testWidgets('clearing the destination goes back to the driver', (
    tester,
  ) async {
    final reports = FakeReportsService(reports: [_near('a', 100)]);
    await _pumpHome(
      tester,
      location: FakeLocationService([const LocationResult.success(_here, 10)]),
      reports: reports,
      search: FakeGeocodingService(results: [_destination]),
    );
    await _chooseDestination(tester);
    expect(reports.lastCenter, _destination.position);

    await tester.tap(find.byKey(DestinationBar.clearKey));
    await tester.pumpAndSettle();

    expect(reports.lastCenter, _here);
    expect(reports.lastRadius, 2000);
    expect(find.byKey(ParkingMapView.destinationMarkerKey), findsNothing);
    expect(find.text('לאן נוסעים? חפשו יעד'), findsOneWidget);
    expect(find.text('חניה פנויה אחת'), findsOneWidget);

    await _unmount(tester);
  });

  testWidgets('search works without location permission (FR-5)', (
    tester,
  ) async {
    final reports = FakeReportsService(reports: [_near('a', 300)]);
    await _pumpHome(
      tester,
      location: FakeLocationService([
        const LocationResult.failure(LocationIssue.permissionDenied),
      ]),
      reports: reports,
      search: FakeGeocodingService(results: [_destination]),
    );
    expect(find.text('אין גישה למיקום'), findsOneWidget);
    expect(reports.calls, 0);

    await _chooseDestination(tester);

    expect(reports.lastCenter, _destination.position);
    expect(find.byType(ReportMarker), findsOneWidget);
    expect(find.text('חניה פנויה אחת ליד היעד'), findsOneWidget);
    expect(
      find.text('המיקום שלך לא זמין · מוצגות חניות סביב היעד'),
      findsOneWidget,
    );
    // Still no position for the driver: nothing pretends to be "here".
    expect(find.byKey(ParkingMapView.userLocationDotKey), findsNothing);

    // Clearing returns to the full "no location" explanation.
    await tester.tap(find.byKey(DestinationBar.clearKey));
    await tester.pumpAndSettle();
    expect(find.text('אין גישה למיקום'), findsOneWidget);
    expect(find.byType(ReportMarker), findsNothing);

    await _unmount(tester);
  });

  testWidgets('loading near the destination fails: "נסה שוב" retries there', (
    tester,
  ) async {
    final reports = FakeReportsService(reports: []);
    await _pumpHome(
      tester,
      location: FakeLocationService([const LocationResult.success(_here, 10)]),
      reports: reports,
      search: FakeGeocodingService(results: [_destination]),
    );
    reports.fail = true;
    await _chooseDestination(tester);
    expect(find.text('לא הצלחנו לטעון את החניות'), findsOneWidget);

    reports.fail = false;
    reports.reports = [_near('a', 100)];
    await tester.tap(find.text('נסה שוב'));
    await tester.pumpAndSettle();
    expect(reports.lastCenter, _destination.position);
    expect(find.byType(ReportMarker), findsOneWidget);

    await _unmount(tester);
  });

  testWidgets('back from S-3 without choosing keeps everything as it was', (
    tester,
  ) async {
    final reports = FakeReportsService(reports: [_near('a', 100)]);
    await _pumpHome(
      tester,
      location: FakeLocationService([const LocationResult.success(_here, 10)]),
      reports: reports,
      search: FakeGeocodingService(results: []),
    );
    final calls = reports.calls;

    await tester.tap(find.byKey(DestinationBar.openSearchKey));
    await tester.pumpAndSettle();
    // The system back button / gesture.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(reports.calls, calls);
    expect(find.text('לאן נוסעים? חפשו יעד'), findsOneWidget);
    expect(find.byKey(ParkingMapView.destinationMarkerKey), findsNothing);

    await _unmount(tester);
  });

  testWidgets('NFR-9 · 320×568, text 200%: destination states fit', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final reports = FakeReportsService(reports: []);
    await _pumpHome(
      tester,
      location: FakeLocationService([
        const LocationResult.failure(LocationIssue.permissionDenied),
      ]),
      reports: reports,
      search: FakeGeocodingService(results: [_destination]),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);

    await _chooseDestination(tester); // empty + "no location" notice
    expect(find.text('אין כרגע דיווחים פעילים ליד היעד'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await _unmount(tester);
  });
}
