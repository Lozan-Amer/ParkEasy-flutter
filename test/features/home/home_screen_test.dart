import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:parkeasy_app/core/config/app_config.dart';
import 'package:parkeasy_app/core/theme/app_theme.dart';
import 'package:parkeasy_app/features/home/home_screen.dart';
import 'package:parkeasy_app/features/map/location_service.dart';
import 'package:parkeasy_app/features/map/widgets/location_status_card.dart';
import 'package:parkeasy_app/features/map/widgets/parking_map_view.dart';
import 'package:parkeasy_app/features/map/widgets/report_marker.dart';
import 'package:parkeasy_app/features/reports/reports_service.dart';
import 'package:parkeasy_app/models/parking_report.dart';

import '../../helpers/fakes.dart';
import '../../helpers/test_data.dart';

// Widget tests of feature 1 (FR-4, FR-5, FR-7 / US-2) on the real
// HomeScreen, with fake location and report services.

const _config = AppConfig(
  supabaseUrl: 'https://example.supabase.co',
  supabaseKey: 'public-key',
  devTestEmail: '',
  devTestPassword: '',
);

const _here = LatLng(32.7, 35.5);

NearbyReport _nearby(ParkingReport report, double meters) =>
    NearbyReport(report: report, distanceMeters: meters);

Future<void> _pumpHome(
  WidgetTester tester, {
  required FakeLocationService location,
  required FakeReportsService reports,
  double textScale = 1,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      // Lets a test simulate the "large text" accessibility setting.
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
        showMapTiles: false,
        serverClock: serverClockAt(),
      ),
    ),
  );
  await tester.pump(); // location answer
  await tester.pump(); // reports answer
}

/// Removes the screen so its 30-second timer is cancelled.
Future<void> _unmount(WidgetTester tester) =>
    tester.pumpWidget(const SizedBox.shrink());

void main() {
  group('FR-4 · location available', () {
    testWidgets('shows the location, the markers and the counter', (
      tester,
    ) async {
      final location = FakeLocationService([
        const LocationResult.success(_here, 12),
      ]);
      final reports = FakeReportsService(
        reports: [
          _nearby(makeReport(id: 'a'), 100),
          _nearby(
            makeReport(
              id: 'b',
              paymentType: PaymentType.metered,
              latitude: 32.7036,
            ),
            400,
          ),
        ],
      );

      await _pumpHome(tester, location: location, reports: reports);

      expect(find.byKey(ParkingMapView.userLocationDotKey), findsOneWidget);
      expect(find.byType(ReportMarker), findsNWidgets(2));
      expect(find.text('2 חניות פנויות'), findsOneWidget);
      expect(find.byTooltip('מרכז את המפה על המיקום שלי'), findsOneWidget);
      expect(find.byType(LocationStatusCard), findsNothing);
      // Reports were loaded around the driver's location.
      expect(reports.lastCenter, _here);

      await _unmount(tester);
    });

    testWidgets('does not show a report whose time has run out (FR-11)', (
      tester,
    ) async {
      final location = FakeLocationService([
        const LocationResult.success(_here, 12),
      ]);
      final reports = FakeReportsService(
        reports: [
          _nearby(makeReport(id: 'active'), 100),
          _nearby(
            makeReport(id: 'expired', expiresIn: const Duration(minutes: -1)),
            200,
          ),
        ],
      );

      await _pumpHome(tester, location: location, reports: reports);

      expect(find.byType(ReportMarker), findsOneWidget);
      expect(find.text('חניה פנויה אחת'), findsOneWidget);

      await _unmount(tester);
    });

    testWidgets('no reports nearby shows the empty message', (tester) async {
      final location = FakeLocationService([
        const LocationResult.success(_here, 12),
      ]);

      await _pumpHome(
        tester,
        location: location,
        reports: FakeReportsService(),
      );

      expect(find.byType(ReportMarker), findsNothing);
      expect(find.text('אין כרגע חניות פנויות ברדיוס 2 ק״מ'), findsOneWidget);

      await _unmount(tester);
    });

    testWidgets('shows "locating" while waiting for the GPS', (tester) async {
      final location = FakeLocationService([
        const LocationResult.success(_here, 12),
      ])..pending = Completer<LocationResult>();

      await _pumpHome(
        tester,
        location: location,
        reports: FakeReportsService(),
      );

      expect(find.text('מאתרים את המיקום שלך…'), findsOneWidget);
      expect(find.byType(ReportMarker), findsNothing);

      await _unmount(tester);
    });
  });

  group('FR-5 / US-2 · no location', () {
    testWidgets('permission denied: explanation, actions, no fake position', (
      tester,
    ) async {
      final location = FakeLocationService([
        const LocationResult.failure(LocationIssue.permissionDenied),
      ]);
      final reports = FakeReportsService(reports: [_nearby(makeReport(), 100)]);

      await _pumpHome(tester, location: location, reports: reports);

      expect(find.text('אין גישה למיקום'), findsOneWidget);
      expect(
        find.textContaining('כדי לראות חניות סביבך ולדווח אפשר/י גישה למיקום'),
        findsOneWidget,
      );
      expect(
        find.textContaining('דיווח על חניה פנויה יתאפשר רק אחרי שיתקבל מיקום'),
        findsOneWidget,
      );
      expect(find.text('אפשר גישה למיקום'), findsOneWidget);
      expect(find.text('להגדרות'), findsOneWidget);
      // No default location is shown as the driver's, and nothing is loaded.
      expect(find.byKey(ParkingMapView.userLocationDotKey), findsNothing);
      expect(find.byType(ReportMarker), findsNothing);
      expect(reports.calls, 0);
      expect(find.byTooltip('מרכז את המפה על המיקום שלי'), findsNothing);

      await _unmount(tester);
    });

    testWidgets('"אפשר גישה למיקום" asks again and then shows the map', (
      tester,
    ) async {
      final location = FakeLocationService([
        const LocationResult.failure(LocationIssue.permissionDenied),
        const LocationResult.success(_here, 12),
      ]);
      final reports = FakeReportsService(reports: [_nearby(makeReport(), 100)]);

      await _pumpHome(tester, location: location, reports: reports);
      await tester.tap(find.text('אפשר גישה למיקום'));
      await tester.pump();
      await tester.pump();

      expect(location.getLocationCalls, 2);
      expect(find.byType(LocationStatusCard), findsNothing);
      expect(find.byType(ReportMarker), findsOneWidget);

      await _unmount(tester);
    });

    testWidgets('denied forever: the button opens the app settings', (
      tester,
    ) async {
      final location = FakeLocationService([
        const LocationResult.failure(LocationIssue.permissionDeniedForever),
      ]);

      await _pumpHome(
        tester,
        location: location,
        reports: FakeReportsService(),
      );
      await tester.tap(find.text('להגדרות'));
      await tester.pump();

      expect(location.openAppSettingsCalls, 1);

      await _unmount(tester);
    });

    testWidgets('location services off: opens the location settings', (
      tester,
    ) async {
      final location = FakeLocationService([
        const LocationResult.failure(LocationIssue.serviceDisabled),
      ]);

      await _pumpHome(
        tester,
        location: location,
        reports: FakeReportsService(),
      );

      expect(find.text('שירותי המיקום כבויים'), findsOneWidget);
      await tester.tap(find.text('להגדרות המיקום'));
      await tester.pump();
      expect(location.openLocationSettingsCalls, 1);

      await _unmount(tester);
    });

    testWidgets('timeout: same explanation with "נסה שוב" that retries', (
      tester,
    ) async {
      final location = FakeLocationService([
        const LocationResult.failure(LocationIssue.timeout),
        const LocationResult.success(_here, 12),
      ]);

      await _pumpHome(
        tester,
        location: location,
        reports: FakeReportsService(),
      );

      expect(find.text('לא הצלחנו לקבל את המיקום שלך'), findsOneWidget);
      expect(
        find.textContaining('כדי לראות חניות סביבך ולדווח אפשר/י גישה למיקום'),
        findsOneWidget,
      );
      await tester.tap(find.text('נסה שוב'));
      await tester.pump();
      await tester.pump();

      expect(location.getLocationCalls, 2);
      expect(find.byType(LocationStatusCard), findsNothing);

      await _unmount(tester);
    });
  });

  group('Loading reports fails', () {
    testWidgets('shows an error with "נסה שוב" that loads again', (
      tester,
    ) async {
      final location = FakeLocationService([
        const LocationResult.success(_here, 12),
      ]);
      final reports = FakeReportsService(fail: true);

      await _pumpHome(tester, location: location, reports: reports);

      expect(find.text('לא הצלחנו לטעון את החניות'), findsOneWidget);
      expect(find.byType(ReportMarker), findsNothing);

      reports
        ..fail = false
        ..reports = [_nearby(makeReport(), 100)];
      await tester.tap(find.text('נסה שוב'));
      await tester.pump();
      await tester.pump();

      expect(reports.calls, 2);
      expect(find.text('לא הצלחנו לטעון את החניות'), findsNothing);
      expect(find.byType(ReportMarker), findsOneWidget);

      await _unmount(tester);
    });
  });

  testWidgets('moving 300 m or more reloads the reports', (tester) async {
    final location = FakeLocationService([
      const LocationResult.success(_here, 12),
    ]);
    final reports = FakeReportsService();

    await _pumpHome(tester, location: location, reports: reports);
    expect(reports.calls, 1);

    // About 110 m: no reload.
    location.positions.add(const LatLng(32.701, 35.5));
    await tester.pump();
    expect(reports.calls, 1);

    // About 440 m from the first load: reload.
    location.positions.add(const LatLng(32.704, 35.5));
    await tester.pump();
    await tester.pump();
    expect(reports.calls, 2);

    await _unmount(tester);
  });

  // NFR-9 · every message must fit a small phone with large text.
  // A layout overflow throws in a widget test, so "no exception" = "fits".
  group(
    'NFR-9 · small screen (320×568) with text at 200% (Android maximum)',
    () {
      final cases = <String, LocationResult>{
        'located': const LocationResult.success(_here, 12),
        'permission denied': const LocationResult.failure(
          LocationIssue.permissionDenied,
        ),
        'denied forever': const LocationResult.failure(
          LocationIssue.permissionDeniedForever,
        ),
        'services off': const LocationResult.failure(
          LocationIssue.serviceDisabled,
        ),
        'timeout': const LocationResult.failure(LocationIssue.timeout),
      };
      for (final entry in cases.entries) {
        testWidgets('${entry.key}: no overflow', (tester) async {
          tester.view.physicalSize = const Size(320, 568);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          await _pumpHome(
            tester,
            location: FakeLocationService([entry.value]),
            reports: FakeReportsService(reports: []),
            textScale: 2.0,
          );

          expect(tester.takeException(), isNull);
          await _unmount(tester);
        });
      }

      testWidgets('located with a marker of every type: no overflow', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await _pumpHome(
          tester,
          location: FakeLocationService([
            const LocationResult.success(_here, 12),
          ]),
          reports: FakeReportsService(
            reports: [
              for (final (i, type) in PaymentType.values.indexed)
                _nearby(
                  makeReport(
                    id: 'r$i',
                    paymentType: type,
                    latitude: 32.7 - i * 0.0004,
                  ),
                  50.0 * i,
                ),
            ],
          ),
          textScale: 2.0,
        );

        expect(find.byType(ReportMarker), findsNWidgets(4));
        expect(tester.takeException(), isNull);
        await _unmount(tester);
      });

      testWidgets('load error card: no overflow', (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await _pumpHome(
          tester,
          location: FakeLocationService([
            const LocationResult.success(_here, 12),
          ]),
          reports: FakeReportsService(fail: true),
          textScale: 2.0,
        );

        expect(find.text('לא הצלחנו לטעון את החניות'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await _unmount(tester);
      });
    },
  );
}
