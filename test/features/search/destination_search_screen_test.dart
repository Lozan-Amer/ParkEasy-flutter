import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:parkeasy_app/core/theme/app_theme.dart';
import 'package:parkeasy_app/features/search/destination_search_screen.dart';
import 'package:parkeasy_app/features/search/place_result.dart';

import '../../helpers/fakes.dart';

// Widget tests of S-3 (feature 2, FR-6 / US-3): every state of the search
// screen, with a fake search service.

const _dizengoff = PlaceResult(
  title: 'דיזנגוף 50',
  subtitle: 'תל אביב-יפו',
  position: LatLng(32.0776, 34.7740),
);
const _herzl = PlaceResult(
  title: 'הרצל 10',
  subtitle: 'חיפה',
  position: LatLng(32.8150, 34.9990),
);

/// Opens S-3 from a host screen and remembers what it returned.
Future<List<DestinationSelection?>> _open(
  WidgetTester tester,
  FakeGeocodingService service, {
  LatLng? userPosition,
  double textScale = 1,
}) async {
  final returned = <DestinationSelection?>[];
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
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            returned.add(
              await Navigator.of(context).push<DestinationSelection>(
                MaterialPageRoute(
                  builder: (_) => DestinationSearchScreen(
                    geocodingService: service,
                    userPosition: userPosition,
                  ),
                ),
              ),
            );
          },
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return returned;
}

Future<void> _typeAndSearch(WidgetTester tester, String text) async {
  await tester.enterText(
    find.byKey(DestinationSearchScreen.queryFieldKey),
    text,
  );
  await tester.tap(find.byKey(DestinationSearchScreen.searchButtonKey));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('empty field + "חפש": explanation, and no request is sent', (
    tester,
  ) async {
    final service = FakeGeocodingService(results: [_dizengoff]);
    await _open(tester, service);

    await _typeAndSearch(tester, '   ');
    expect(find.text('הקלידו כתובת או שם מקום'), findsOneWidget);

    await _typeAndSearch(tester, 'א');
    expect(find.text('הקלידו לפחות 2 תווים'), findsOneWidget);

    expect(service.queries, isEmpty);
  });

  testWidgets('shows "מחפשים…" while waiting, and blocks a second search', (
    tester,
  ) async {
    final service = FakeGeocodingService()..pending = Completer();
    await _open(tester, service);

    await tester.enterText(
      find.byKey(DestinationSearchScreen.queryFieldKey),
      'חיפה',
    );
    await tester.tap(find.byKey(DestinationSearchScreen.searchButtonKey));
    await tester.pump();
    expect(find.text('מחפשים…'), findsOneWidget);

    await tester.tap(find.byKey(DestinationSearchScreen.searchButtonKey));
    await tester.pump();
    expect(service.queries, ['חיפה']);

    service.pending!.complete([_herzl]);
    await tester.pumpAndSettle();
    expect(find.text('הרצל 10'), findsOneWidget);
  });

  testWidgets('results: choosing one returns the place and the radius', (
    tester,
  ) async {
    final service = FakeGeocodingService(results: [_dizengoff, _herzl]);
    final returned = await _open(
      tester,
      service,
      userPosition: const LatLng(32.0853, 34.7818),
    );

    await _typeAndSearch(tester, 'דיזנגוף 50');
    expect(find.text('נמצאו 2 תוצאות. בחרו את היעד:'), findsOneWidget);
    expect(find.text('דיזנגוף 50'), findsWidgets);
    expect(find.text('תל אביב-יפו'), findsOneWidget);
    // Distance from the driver, when the location is known.
    expect(find.textContaining('ממך'), findsNWidgets(2));

    await tester.tap(find.text('5 ק״מ'));
    await tester.pump();
    await tester.tap(find.text('תל אביב-יפו'));
    await tester.pumpAndSettle();

    expect(returned.single!.place, _dizengoff);
    expect(returned.single!.radiusMeters, 5000);
  });

  testWidgets('no results: "לא נמצאו תוצאות", nothing is returned', (
    tester,
  ) async {
    final service = FakeGeocodingService(results: []);
    final returned = await _open(tester, service);

    await _typeAndSearch(tester, 'רחוב שלא קיים 999');

    expect(find.text('לא נמצאו תוצאות'), findsOneWidget);
    expect(
      find.textContaining('בדקו את הכתובת או חפשו מקום אחר'),
      findsOneWidget,
    );
    expect(returned, isEmpty); // still on S-3: the map did not move
  });

  testWidgets('service unavailable: message, "נסה שוב" and "חזרה למפה"', (
    tester,
  ) async {
    final service = FakeGeocodingService(fail: true);
    final returned = await _open(tester, service);

    await _typeAndSearch(tester, 'חיפה');
    expect(find.text('החיפוש לא זמין כרגע'), findsOneWidget);
    expect(
      find.textContaining('אפשר עדיין לראות חניות סביב המיקום הנוכחי'),
      findsOneWidget,
    );

    service.fail = false;
    service.results = [_herzl];
    await tester.tap(find.text('נסה שוב'));
    await tester.pumpAndSettle();
    expect(find.text('הרצל 10'), findsOneWidget);
    expect(service.queries, ['חיפה', 'חיפה']);

    service.fail = true;
    await _typeAndSearch(tester, 'עכו');
    await tester.tap(find.text('חזרה למפה'));
    await tester.pumpAndSettle();
    expect(returned, [null]); // back to the map without a destination
  });

  testWidgets('NFR-9 · 320×568 with text at 200%: no overflow in any state', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final service = FakeGeocodingService(results: [_dizengoff, _herzl]);
    await _open(
      tester,
      service,
      userPosition: const LatLng(32.08, 34.78),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);

    await _typeAndSearch(tester, 'דיזנגוף');
    expect(tester.takeException(), isNull);

    service.results = [];
    await _typeAndSearch(tester, 'לא קיים');
    expect(tester.takeException(), isNull);

    service.fail = true;
    await _typeAndSearch(tester, 'חיפה');
    expect(tester.takeException(), isNull);
  });
}
