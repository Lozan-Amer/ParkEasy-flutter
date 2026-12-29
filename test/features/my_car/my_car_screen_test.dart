import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:parkeasy_app/core/config/app_config.dart';
import 'package:parkeasy_app/core/media/photo_service.dart';
import 'package:parkeasy_app/core/theme/app_theme.dart';
import 'package:parkeasy_app/features/home/home_screen.dart';
import 'package:parkeasy_app/features/map/location_service.dart';
import 'package:parkeasy_app/features/my_car/my_car_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fakes.dart';
import '../../helpers/my_car_fakes.dart';
import '../../helpers/sign_check_fakes.dart';

// Widget tests of feature 8: S-8 (US-9).

const _here = LatLng(32.1, 34.8);
const _located = LocationResult.success(_here, 10);

Widget _app(Widget home, {double textScale = 1}) => MaterialApp(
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
  home: home,
);

Future<void> _open(
  WidgetTester tester,
  FakeMyCarService service, {
  LocationResult location = _located,
  FakePhotoService? photos,
  List<Uri>? opened,
  double textScale = 1,
}) async {
  await tester.pumpWidget(
    _app(
      MyCarScreen(
        service: service,
        locationService: FakeLocationService([location]),
        photoService: photos ?? FakePhotoService(),
        navigationService: recordingNavigation(opened ?? []),
        showMapTiles: false,
      ),
      textScale: textScale,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

bool _saveEnabled(WidgetTester tester) =>
    tester
        .widget<FilledButton>(find.byKey(const Key('save-car')))
        .onPressed !=
    null;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('US-9: saves here with a note and a photo, then shows it', (
    tester,
  ) async {
    final service = FakeMyCarService();
    await _open(tester, service);
    await tester.enterText(find.byKey(const Key('car-note')), 'קומה 2');
    await _tap(tester, 'car-take-photo');
    expect(find.byKey(const Key('car-photo-preview')), findsOneWidget);

    await _tap(tester, 'save-car');

    expect(service.row!['latitude'], _here.latitude);
    expect(find.text('קומה 2'), findsOneWidget);
    expect(find.byKey(const Key('car-photo')), findsOneWidget);
    expect(find.text('נווט אל הרכב שלי'), findsOneWidget);
  });

  testWidgets('no camera access: saving without a photo still works', (
    tester,
  ) async {
    final service = FakeMyCarService();
    await _open(
      tester,
      service,
      photos: FakePhotoService([PhotoProblem.accessDenied]),
    );
    await _tap(tester, 'car-take-photo');
    expect(find.textContaining('אין גישה למצלמה'), findsOneWidget);

    await _tap(tester, 'save-car');

    expect(service.row, isNotNull);
  });

  testWidgets('without a location saving is disabled and explained', (
    tester,
  ) async {
    await _open(
      tester,
      FakeMyCarService(),
      location: const LocationResult.failure(LocationIssue.permissionDenied),
    );

    expect(find.text('אין מיקום'), findsOneWidget);
    expect(find.text('פתח הגדרות'), findsOneWidget);
    expect(_saveEnabled(tester), isFalse);
  });

  testWidgets('an inaccurate location can be saved, with a hint', (
    tester,
  ) async {
    await _open(
      tester,
      FakeMyCarService(),
      location: const LocationResult.success(_here, 300),
    );

    expect(find.text('המיקום משוער'), findsOneWidget);
    expect(_saveEnabled(tester), isTrue);
  });

  testWidgets('a failed save keeps the note, without a success message', (
    tester,
  ) async {
    final service = FakeMyCarService()..failUpsert = true;
    await _open(tester, service);
    await tester.enterText(find.byKey(const Key('car-note')), 'קומה 2');

    await _tap(tester, 'save-car');

    expect(find.textContaining('המיקום לא נשמר'), findsOneWidget);
    expect(find.text('קומה 2'), findsOneWidget);
    expect(find.text('שמרנו איפה חנית.'), findsNothing);
  });

  testWidgets('a double tap saves once', (tester) async {
    final service = FakeMyCarService()..pending = Completer<void>();
    await _open(tester, service);
    final button = find.byKey(const Key('save-car'));
    await tester.tap(button);
    await tester.tap(button);
    await tester.pump();
    service.pending!.complete();
    await tester.pumpAndSettle();

    expect(service.upserts, 1);
  });

  testWidgets('FR-22: navigates to the saved car', (tester) async {
    final opened = <Uri>[];
    await _open(tester, FakeMyCarService.withCar(), opened: opened);

    await _tap(tester, 'navigate-to-car');
    await tester.tap(find.text('Waze'));
    await tester.pumpAndSettle();

    expect(opened.single.toString(), contains('32.700000,35.500000'));
  });

  testWidgets('FR-22: updating replaces the car, and can be cancelled', (
    tester,
  ) async {
    final service = FakeMyCarService.withCar();
    await _open(tester, service);

    await _tap(tester, 'update-car');
    expect(find.textContaining('השמירה תחליף'), findsOneWidget);
    await tester.tap(find.text('ביטול'));
    await tester.pumpAndSettle();
    expect(service.row!['latitude'], 32.7);

    await _tap(tester, 'update-car');
    await _tap(tester, 'save-car');
    expect(service.row!['latitude'], _here.latitude);
    expect(find.byKey(const Key('navigate-to-car')), findsOneWidget);
  });

  testWidgets('FR-22: deletes only after a confirmation', (tester) async {
    final service = FakeMyCarService.withCar();
    await _open(tester, service);

    await _tap(tester, 'delete-car');
    expect(service.row, isNotNull);
    await tester.tap(find.byKey(const Key('confirm-delete-car')));
    await tester.pumpAndSettle();

    expect(service.row, isNull);
    expect(service.photos, isEmpty);
    expect(find.byKey(const Key('save-car')), findsOneWidget);
  });

  testWidgets('NFR-14: without internet the saved car is still shown', (
    tester,
  ) async {
    final service = FakeMyCarService.withCar();
    await service.load();
    service.offline = true;

    await _open(tester, service);

    expect(find.textContaining('אין חיבור'), findsOneWidget);
    expect(find.text('קומה 2'), findsOneWidget);
    expect(find.text('התמונה לא זמינה כרגע.'), findsOneWidget);
  });

  testWidgets('a failed load offers another try', (tester) async {
    final service = FakeMyCarService()..offline = true;
    await _open(tester, service);
    expect(find.textContaining('לא הצלחנו לטעון'), findsOneWidget);

    service.offline = false;
    await tester.tap(find.text('נסה שוב'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('save-car')), findsOneWidget);
  });

  testWidgets('NFR-9: large text on a small screen does not overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await _open(tester, FakeMyCarService.withCar(), textScale: 1.6);
    await _tap(tester, 'update-car');

    expect(tester.takeException(), isNull);
  });

  testWidgets('the car button is on the main screen', (tester) async {
    await tester.pumpWidget(
      _app(
        HomeScreen(
          config: const AppConfig(
            supabaseUrl: 'https://example.supabase.co',
            supabaseKey: 'public-key',
          ),
          locationService: FakeLocationService([_located]),
          reportsService: FakeReportsService(),
          showMapTiles: false,
          serverClock: serverClockAt(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byTooltip('הרכב שלי'), findsOneWidget);
  });
}
