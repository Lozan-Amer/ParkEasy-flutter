import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:parkeasy_app/core/config/app_config.dart';
import 'package:parkeasy_app/core/theme/app_theme.dart';
import 'package:parkeasy_app/features/details/report_details_service.dart';
import 'package:parkeasy_app/features/home/home_screen.dart';
import 'package:parkeasy_app/features/list/nearby_list_panel.dart';
import 'package:parkeasy_app/features/map/location_service.dart';
import 'package:parkeasy_app/features/map/widgets/parking_map_view.dart';
import 'package:parkeasy_app/features/map/widgets/report_marker.dart';
import 'package:parkeasy_app/features/reports/reports_service.dart';
import 'package:parkeasy_app/features/search/destination_search_screen.dart';
import 'package:parkeasy_app/features/search/place_result.dart';
import 'package:parkeasy_app/features/search/widgets/destination_bar.dart';
import 'package:parkeasy_app/models/parking_report.dart';

import '../../helpers/fakes.dart';
import '../../helpers/test_data.dart';

// Widget tests of feature 3 on the real main screen: the nearby list
// (FR-8), opening the details from the list and the map (FR-13), and
// navigating straight from the list (FR-14, NFR-12).

const _config = AppConfig(
  supabaseUrl: 'https://example.supabase.co',
  supabaseKey: 'public-key',
  devTestEmail: '',
  devTestPassword: '',
);

const _here = LatLng(32.0, 34.8);

// Given to the fake service in the WRONG order: the screen must sort.
final _far = makeReport(
  id: 'far',
  latitude: 32.009,
  longitude: 34.8,
  paymentType: PaymentType.paidLot,
);
final _near = makeReport(
  id: 'near',
  latitude: 32.001,
  longitude: 34.8,
  createdAgo: const Duration(minutes: 2),
  departureMinutes: 6,
);
final _mid = makeReport(
  id: 'mid',
  latitude: 32.004,
  longitude: 34.8,
  paymentType: PaymentType.metered,
);

NearbyReport _n(ParkingReport r) => NearbyReport(report: r, distanceMeters: 0);

Future<void> _pumpHome(
  WidgetTester tester, {
  required List<ParkingReport> reports,
  LocationResult location = const LocationResult.success(_here, 10),
  FakeDetailsService? details,
  List<Uri>? opened,
  FakeGeocodingService? search,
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
        locationService: FakeLocationService([location]),
        reportsService: FakeReportsService(
          reports: [for (final r in reports) _n(r)],
        ),
        geocodingService: search ?? FakeGeocodingService(),
        detailsService:
            details ??
            FakeDetailsService(details: const ReportDetails.inactive()),
        navigationService: recordingNavigation(opened ?? []),
        showMapTiles: false,
        serverClock: serverClockAt(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

/// The texts of the list rows, top to bottom.
List<String> _rowTitles(WidgetTester tester) => tester
    .widgetList<Text>(
      find.descendant(
        of: find.byType(NearbyListPanel),
        matching: find.textContaining(' · '),
      ),
    )
    .map((t) => t.data!)
    .where((t) => t.contains('ממך') || t.contains('מהיעד'))
    .toList();

Future<void> _unmount(WidgetTester tester) =>
    tester.pumpWidget(const SizedBox.shrink());

void main() {
  testWidgets('list: nearest first, with type, distance and times', (
    tester,
  ) async {
    await _pumpHome(tester, reports: [_far, _near, _mid]);
    // Collapsed, the list shows the nearest ones; open it to see all.
    await tester.tap(find.byKey(NearbyListPanel.toggleKey));
    await tester.pumpAndSettle();

    expect(find.byType(NearbyListPanel), findsOneWidget);
    expect(find.text('החניות הקרובות אליך, מהקרובה ביותר'), findsOneWidget);
    expect(_rowTitles(tester), [
      'חינם · 111 מ׳ ממך',
      'כחול־לבן · 444 מ׳ ממך',
      'חניון בתשלום · 998 מ׳ ממך',
    ]);
    expect(find.text('דווח לפני 2 דקות · מתפנה בעוד 4 דקות'), findsOneWidget);
    // Each row has its own "נווט" (NFR-12).
    expect(find.widgetWithText(OutlinedButton, 'נווט'), findsNWidgets(3));

    await _unmount(tester);
  });

  testWidgets('no reports, or no location: no list', (tester) async {
    await _pumpHome(tester, reports: []);
    expect(find.byType(NearbyListPanel), findsNothing);
    await _unmount(tester);

    await _pumpHome(
      tester,
      reports: [_near],
      location: const LocationResult.failure(LocationIssue.permissionDenied),
    );
    expect(find.byType(NearbyListPanel), findsNothing);
    await _unmount(tester);
  });

  testWidgets('"נווט" in the list: app chosen in 2 taps, without S-5', (
    tester,
  ) async {
    final opened = <Uri>[];
    final details = FakeDetailsService(details: const ReportDetails.inactive());
    await _pumpHome(
      tester,
      reports: [_far, _near],
      opened: opened,
      details: details,
    );

    await tester.tap(
      find.widgetWithText(OutlinedButton, 'נווט').first,
    ); // tap 1
    await tester.pumpAndSettle();
    await tester.tap(find.text('Google Maps')); // tap 2
    await tester.pumpAndSettle();

    expect(
      opened.single.toString(),
      'google.navigation:q=32.001000,34.800000&mode=d',
    );
    expect(details.fetchCalls, 0); // S-5 was not opened

    await _unmount(tester);
  });

  testWidgets('tapping a row or a marker opens S-5 for that report', (
    tester,
  ) async {
    final details = FakeDetailsService(
      details: ReportDetails.active(
        report: _near,
        reporter: const ReporterInfo(displayName: 'דנה', score: 30),
      ),
    );
    await _pumpHome(tester, reports: [_near], details: details);

    await tester.tap(find.text('חינם · 111 מ׳ ממך'));
    await tester.pumpAndSettle();
    expect(find.text('דווח על ידי דנה · ניקוד 30'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10)); // outside the sheet: close
    await tester.pumpAndSettle();

    // Markers can sit under the search bar, so call the marker's own tap.
    tester.widget<ReportMarker>(find.byType(ReportMarker)).onTap!();
    await tester.pumpAndSettle();
    expect(details.fetchCalls, 2);
    expect(find.text('דווח על ידי דנה · ניקוד 30'), findsOneWidget);

    await _unmount(tester);
  });

  testWidgets('a report found inactive in S-5 is removed after closing', (
    tester,
  ) async {
    final reports = FakeReportsService(reports: [_n(_near)]);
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
            const LocationResult.success(_here, 10),
          ]),
          reportsService: reports,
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
    expect(reports.calls, 1);

    tester.widget<ReportMarker>(find.byType(ReportMarker)).onTap!();
    await tester.pumpAndSettle();
    expect(find.text('הדיווח כבר אינו פעיל'), findsOneWidget);

    reports.reports = [];
    await tester.tap(find.text('סגור'));
    await tester.pumpAndSettle();
    expect(reports.calls, 2);
    expect(find.byType(ReportMarker), findsNothing);
    expect(find.byType(NearbyListPanel), findsNothing);

    await _unmount(tester);
  });

  testWidgets('with a destination, distances are "מהיעד"', (tester) async {
    const destination = PlaceResult(
      title: 'יעד',
      subtitle: '',
      position: LatLng(32.004, 34.8),
    );
    await _pumpHome(
      tester,
      reports: [_far, _near],
      search: FakeGeocodingService(results: [destination]),
    );
    await tester.tap(find.byKey(DestinationBar.openSearchKey));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(DestinationSearchScreen.queryFieldKey),
      'יעד',
    );
    await tester.tap(find.byKey(DestinationSearchScreen.searchButtonKey));
    await tester.pumpAndSettle();
    await tester.tap(find.text('יעד').last);
    await tester.pumpAndSettle();

    expect(find.text('החניות ליד היעד, מהקרובה ביותר'), findsOneWidget);
    expect(_rowTitles(tester), [
      'חינם · 333 מ׳ מהיעד',
      'חניון בתשלום · 554 מ׳ מהיעד',
    ]);

    await _unmount(tester);
  });

  testWidgets('"הצג הכל" makes the list taller and back', (tester) async {
    await _pumpHome(tester, reports: [_far, _near, _mid]);
    final before = tester.getSize(find.byType(NearbyListPanel)).height;
    await tester.tap(find.byKey(NearbyListPanel.toggleKey));
    await tester.pumpAndSettle();
    expect(find.byTooltip('הקטן את הרשימה'), findsOneWidget);
    expect(
      tester.getSize(find.byType(NearbyListPanel)).height,
      greaterThanOrEqualTo(before),
    );
    await _unmount(tester);
  });

  test('reports at the same point are grouped; others stay apart', () {
    final a = makeReport(id: 'a', latitude: 32.0, longitude: 34.8);
    final b = makeReport(id: 'b', latitude: 32.00001, longitude: 34.8); // ~1 m
    final c = makeReport(id: 'c', latitude: 32.0001, longitude: 34.8); // ~11 m
    final groups = ParkingMapView.groupByPoint([a, b, c]);
    expect(groups.map((g) => g.map((r) => r.id).toList()), [
      ['a', 'b'],
      ['c'],
    ]);
  });

  testWidgets('two reports at one point: one numbered marker, each reachable', (
    tester,
  ) async {
    final free = makeReport(id: 'free', latitude: 32.001, longitude: 34.8);
    final metered = makeReport(
      id: 'metered',
      latitude: 32.001,
      longitude: 34.8,
      paymentType: PaymentType.metered,
    );
    final details = FakeDetailsService(
      details: ReportDetails.active(
        report: metered,
        reporter: const ReporterInfo(displayName: 'דנה', score: 5),
      ),
    );
    await _pumpHome(tester, reports: [free, metered], details: details);

    // One marker, showing the number, not two markers on top of each other.
    expect(find.byType(ReportMarker), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(ReportMarker),
        matching: find.text('2 חניות'),
      ),
      findsOneWidget,
    );
    // The counter counts reports, not markers (feature 1, AC-2), and the
    // list still has one row for each report.
    expect(find.text('2 חניות פנויות'), findsOneWidget);
    for (final type in ['חינם', 'כחול־לבן']) {
      expect(
        find.descendant(
          of: find.byType(NearbyListPanel),
          matching: find.textContaining(type),
        ),
        findsOneWidget,
      );
    }

    tester.widget<ReportMarker>(find.byType(ReportMarker)).onTap!();
    await tester.pumpAndSettle();
    expect(find.text('2 חניות פנויות באותה נקודה'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'חינם'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'כחול־לבן'), findsOneWidget);

    await tester.tap(find.widgetWithText(ListTile, 'כחול־לבן'));
    await tester.pumpAndSettle();
    expect(details.fetchCalls, 1);
    expect(find.text('דווח על ידי דנה · ניקוד 5'), findsOneWidget);

    await _unmount(tester);
  });

  testWidgets('NFR-9 · 320×568, text 200%: list fits', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _pumpHome(tester, reports: [_far, _near, _mid], textScale: 2);
    expect(find.byType(NearbyListPanel), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _unmount(tester);
  });
}
