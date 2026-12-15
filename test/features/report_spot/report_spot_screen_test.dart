import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:parkeasy_app/core/theme/app_theme.dart';
import 'package:parkeasy_app/features/map/location_service.dart';
import 'package:parkeasy_app/features/report_spot/report_spot_screen.dart';

import '../../helpers/fakes.dart';
import '../../helpers/report_spot_fakes.dart';
import '../../helpers/test_data.dart';

// Widget tests of S-4 (report a free spot, FR-10 to FR-12, US-4), with a
// fake location service and a fake database.

const _here = LatLng(32.0, 34.8);

const _accurate = LocationResult.success(_here, 12);
const _inaccurate = LocationResult.success(_here, 80);
const _noLocation = LocationResult.failure(LocationIssue.timeout);

/// Opens S-4 from a host screen; returns what the screen returned.
Future<List<bool>> _open(
  WidgetTester tester, {
  required FakeLocationService location,
  required FakeReportSpotService service,
  Size size = const Size(400, 900),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final returned = <bool>[];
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
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => returned.add(
              await openReportSpotScreen(
                context,
                locationService: location,
                reportSpotService: service,
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return returned;
}

Future<void> _tapSubmit(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('report-submit')));
  await tester.tap(find.byKey(const Key('report-submit')));
  await tester.pump();
}

bool _submitEnabled(WidgetTester tester) {
  return tester
          .widget<FilledButton>(find.byKey(const Key('report-submit')))
          .onPressed !=
      null;
}

void main() {
  testWidgets('opens with defaults: 5 minutes, free, button enabled', (
    tester,
  ) async {
    await _open(
      tester,
      location: FakeLocationService([_accurate]),
      service: FakeReportSpotService(),
    );

    expect(find.text('הדיווח יישמר במיקום הנוכחי שלך'), findsOneWidget);
    expect(
      tester.widget<ChoiceChip>(find.byKey(const Key('departure-5'))).selected,
      isTrue,
    );
    expect(
      tester.widget<ChoiceChip>(find.byKey(const Key('type-free'))).selected,
      isTrue,
    );
    expect(_submitEnabled(tester), isTrue);
  });

  testWidgets('one tap saves a report with the defaults and returns true', (
    tester,
  ) async {
    final service = FakeReportSpotService();
    final returned = await _open(
      tester,
      location: FakeLocationService([_accurate]),
      service: service,
    );

    await _tapSubmit(tester);
    await tester.pumpAndSettle();

    final row = service.inserted.single;
    expect(row['duration_minutes'], 5);
    expect(row['payment_type'], 'free');
    expect(row['note'], isNull);
    expect(row['latitude'], _here.latitude);
    expect(returned, [true]);
    expect(find.textContaining('הדיווח פורסם'), findsOneWidget);
  });

  testWidgets('the chosen time, type and note are saved', (tester) async {
    final service = FakeReportSpotService();
    await _open(
      tester,
      location: FakeLocationService([_accurate]),
      service: service,
    );

    await tester.tap(find.byKey(const Key('departure-30')));
    await tester.tap(find.byKey(const Key('type-metered')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('report-note')));
    await tester.enterText(find.byKey(const Key('report-note')), 'ליד הגן');
    expect(find.textContaining('30 דקות ועוד 10 דקות'), findsOneWidget);
    await _tapSubmit(tester);
    await tester.pumpAndSettle();

    final row = service.inserted.single;
    expect(row['duration_minutes'], 30);
    expect(row['payment_type'], 'metered');
    expect(row['note'], 'ליד הגן');
  });

  testWidgets(
    'FR-12: an inaccurate position disables the button; retry fixes it',
    (tester) async {
      final location = FakeLocationService([_inaccurate, _accurate]);
      await _open(tester, location: location, service: FakeReportSpotService());

      expect(find.text('המיקום לא מדויק מספיק'), findsOneWidget);
      expect(find.textContaining('כ־80 מ׳'), findsOneWidget);
      expect(_submitEnabled(tester), isFalse);

      await tester.tap(find.byKey(const Key('report-retry-location')));
      await tester.pumpAndSettle();

      expect(find.text('הדיווח יישמר במיקום הנוכחי שלך'), findsOneWidget);
      expect(_submitEnabled(tester), isTrue);
    },
  );

  testWidgets(
    'FR-12: an inaccurate position can be confirmed by hand and reported',
    (tester) async {
      final service = FakeReportSpotService();
      await _open(
        tester,
        location: FakeLocationService([_inaccurate]),
        service: service,
      );

      expect(_submitEnabled(tester), isFalse);
      await tester.tap(find.byKey(const Key('report-confirm-location')));
      await tester.pump();
      expect(_submitEnabled(tester), isTrue);

      await _tapSubmit(tester);
      await tester.pumpAndSettle();
      expect(service.inserted, hasLength(1));
    },
  );

  testWidgets('no fresh position in 10 seconds: the map position is used after '
      'the driver confirms it', (tester) async {
    final location = FakeLocationService([_accurate])
      ..pending = Completer<LocationResult>();
    final service = FakeReportSpotService();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ReportSpotScreen(
          locationService: location,
          reportSpotService: service,
          fallbackPosition: _here,
        ),
      ),
    );
    expect(find.text('מאתרים את המיקום שלך…'), findsOneWidget);

    await tester.pump(const Duration(seconds: 11));
    expect(find.text('המיקום לא מדויק מספיק'), findsOneWidget);
    expect(_submitEnabled(tester), isFalse);

    await tester.tap(find.byKey(const Key('report-confirm-location')));
    await tester.pump();
    await _tapSubmit(tester);
    await tester.pumpAndSettle();
    expect(service.inserted.single['latitude'], _here.latitude);
  });

  testWidgets('no location: explained, and the button is disabled', (
    tester,
  ) async {
    await _open(
      tester,
      location: FakeLocationService([_noLocation]),
      service: FakeReportSpotService(),
    );

    expect(find.text('אין מיקום'), findsOneWidget);
    expect(_submitEnabled(tester), isFalse);
  });

  testWidgets('FR-12: an own report nearby shows a message and stays open', (
    tester,
  ) async {
    final service = FakeReportSpotService(
      myActiveReports: [
        makeReport(latitude: 32.0003, longitude: 34.8, userId: 'me'),
      ],
    );
    final returned = await _open(
      tester,
      location: FakeLocationService([_accurate]),
      service: service,
    );

    await _tapSubmit(tester);
    await tester.pumpAndSettle();

    expect(find.textContaining('כבר יש לך דיווח פעיל קרוב'), findsOneWidget);
    expect(service.inserted, isEmpty);
    expect(returned, isEmpty);
  });

  testWidgets('no network: message shown, choices kept, can try again', (
    tester,
  ) async {
    final service = FakeReportSpotService(failNetwork: true);
    await _open(
      tester,
      location: FakeLocationService([_accurate]),
      service: service,
    );

    await tester.tap(find.byKey(const Key('departure-15')));
    await _tapSubmit(tester);
    await tester.pumpAndSettle();

    expect(find.textContaining('הדיווח לא נשמר'), findsOneWidget);
    expect(
      tester.widget<ChoiceChip>(find.byKey(const Key('departure-15'))).selected,
      isTrue,
    );

    service.failNetwork = false;
    await _tapSubmit(tester);
    await tester.pumpAndSettle();
    expect(service.inserted, hasLength(1));
  });

  testWidgets('while saving the button is disabled: a double tap saves once', (
    tester,
  ) async {
    final service = FakeReportSpotService()..pending = Completer<void>();
    await _open(
      tester,
      location: FakeLocationService([_accurate]),
      service: service,
    );

    await _tapSubmit(tester);
    expect(find.text('שומר…'), findsOneWidget);
    await tester.tap(
      find.byKey(const Key('report-submit')),
      warnIfMissed: false,
    );
    await tester.pump();

    expect(service.inserted, hasLength(1));
    service.pending!.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('going back without saving returns false', (tester) async {
    final returned = await _open(
      tester,
      location: FakeLocationService([_accurate]),
      service: FakeReportSpotService(),
    );

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(returned, [false]);
  });

  testWidgets('NFR-9 · 320×568 with text at 200%: S-4 fits', (tester) async {
    await _open(
      tester,
      location: FakeLocationService([_inaccurate]),
      service: FakeReportSpotService(),
      size: const Size(320, 568),
      textScale: 2,
    );

    expect(tester.takeException(), isNull);
  });
}
