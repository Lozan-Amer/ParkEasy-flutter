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
import 'package:parkeasy_app/features/reports/reports_service.dart';
import 'package:parkeasy_app/features/sign_check/sign_check_screen.dart';
import 'package:parkeasy_app/features/sign_check/sign_result_screen.dart';

import '../../helpers/fakes.dart';
import '../../helpers/sign_check_fakes.dart';
import '../../helpers/test_data.dart';

// Widget tests of feature 7: S-10 and S-11 (US-11 to US-14).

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

Future<void> _tap(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

bool _checkEnabled(WidgetTester tester) =>
    tester
        .widget<FilledButton>(find.byKey(const Key('check-sign')))
        .onPressed !=
    null;

/// Opens S-10, takes a photo and presses "בדוק את השלט".
Future<FakeSignCheckService> _checkSign(
  WidgetTester tester,
  List<Object?> answers, {
  FakePhotoService? photos,
}) async {
  final service = FakeSignCheckService(answers);
  await tester.pumpWidget(
    _app(
      SignCheckScreen(
        service: service,
        photoService: photos ?? FakePhotoService(),
      ),
    ),
  );
  await _tap(tester, 'take-photo');
  await _tap(tester, 'check-sign');
  return service;
}

void main() {
  group('US-11 · photo and confirmation', () {
    testWidgets('nothing is sent before the driver confirms', (tester) async {
      final service = FakeSignCheckService([signAnswer()]);
      await tester.pumpWidget(
        _app(
          SignCheckScreen(service: service, photoService: FakePhotoService()),
        ),
      );
      expect(_checkEnabled(tester), isFalse);

      await _tap(tester, 'take-photo');

      expect(find.byKey(const Key('sign-photo')), findsOneWidget);
      expect(find.text('בדוק את השלט'), findsOneWidget);
      expect(find.text('צלם מחדש'), findsOneWidget);
      expect(service.requests, isEmpty);
    });

    testWidgets('a retaken photo replaces the first one', (tester) async {
      final service = FakeSignCheckService([signAnswer()]);
      await tester.pumpWidget(
        _app(
          SignCheckScreen(service: service, photoService: FakePhotoService()),
        ),
      );
      await _tap(tester, 'take-photo');
      await _tap(tester, 'retake-photo');
      await _tap(tester, 'check-sign');

      expect(service.requests.single['images'], hasLength(1));
    });

    testWidgets('loading is shown, and a double tap sends one request', (
      tester,
    ) async {
      final service = FakeSignCheckService([signAnswer()])
        ..pending = Completer<void>();
      await tester.pumpWidget(
        _app(
          SignCheckScreen(service: service, photoService: FakePhotoService()),
        ),
      );
      await _tap(tester, 'take-photo');
      final button = find.byKey(const Key('check-sign'));
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.tap(button);
      await tester.pump();

      expect(find.text('בודקים את השלט…'), findsOneWidget);
      expect(_checkEnabled(tester), isFalse);
      expect(service.requests, hasLength(1));

      service.pending!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(SignResultScreen), findsOneWidget);
    });

    testWidgets('allowed: until when, permit and unknown payment', (
      tester,
    ) async {
      await _checkSign(tester, [signAnswer()]);

      expect(find.text('✓'), findsOneWidget);
      expect(find.text('מותר לפי המידע שנקלט'), findsOneWidget);
      expect(find.text('19:00'), findsOneWidget);
      expect(find.text('אזור 3'), findsOneWidget);
      expect(find.text('לא ידוע מהשלט'), findsOneWidget); // payment
      expect(find.text('נבדק לפי השעה עכשיו: 18:00'), findsOneWidget);
      expect(find.textContaining('לא אומרת אם המקום פנוי'), findsOneWidget);
    });

    testWidgets('paid parking: the end is unknown, not unlimited', (
      tester,
    ) async {
      await _checkSign(tester, [
        signAnswer(until: null, payment: true, zone: null),
      ]);

      expect(find.text('נדרש'), findsOneWidget);
      expect(find.text('לא ידוע מהשלט'), findsOneWidget); // until when
    });

    testWidgets('prohibited', (tester) async {
      await _checkSign(tester, [
        signAnswer(status: 'prohibited', until: null, zone: null),
      ]);

      expect(find.text('✕'), findsOneWidget);
      expect(find.text('אסור לפי המידע שנקלט'), findsOneWidget);
      expect(find.text('עד מתי: '), findsNothing);
    });
  });

  group('US-12 · the zone permit', () {
    testWidgets('the zone is sent, and is required after "יש לי תו"', (
      tester,
    ) async {
      final service = FakeSignCheckService([signAnswer()]);
      await tester.pumpWidget(
        _app(
          SignCheckScreen(service: service, photoService: FakePhotoService()),
        ),
      );
      await _tap(tester, 'take-photo');
      await _tap(tester, 'permit-hasPermit');
      expect(_checkEnabled(tester), isFalse);

      await tester.enterText(find.byKey(const Key('permit-zone')), '3');
      await tester.pump();
      await _tap(tester, 'check-sign');

      expect(service.requests.single['permit'], {'kind': 'zone', 'zone': '3'});
    });

    testWidgets('a missing answer is asked for, without a new photo', (
      tester,
    ) async {
      final service = await _checkSign(tester, [
        uncertainAnswer(
          code: 'permit_zone_unknown',
          action: 'answer_permit',
          zone: '3',
          explanation: 'האם יש לך תו לאזור 3?',
        ),
        signAnswer(),
      ]);
      expect(find.text('האם יש לך תו לאזור 3?'), findsOneWidget);
      expect(find.text('יש לי תו לאזור אחר'), findsOneWidget);
      expect(find.text('אין לי תו של הרשות הזו'), findsOneWidget);

      await _tap(tester, 'answer-same-zone');

      expect(find.text('מותר לפי המידע שנקלט'), findsOneWidget);
      expect(service.requests.last, {
        'scan_id': 'scan-1',
        'permit': {'kind': 'zone', 'zone': '3'},
      });
    });
  });

  group('US-13 · the photo is not enough', () {
    testWidgets('a second photo is judged together with the first', (
      tester,
    ) async {
      final service = await _checkSign(tester, [
        uncertainAnswer(
          code: 'sign_cut_off',
          action: 'add_photo',
          explanation: 'צלמו גם את השלט שמעל.',
        ),
        signAnswer(),
      ]);
      expect(find.text('⚠'), findsOneWidget);

      await _tap(tester, 'add-photo');
      expect(find.text('2 תמונות ייבדקו יחד'), findsOneWidget);
      await _tap(tester, 'check-sign');

      expect(service.requests.last['images'], hasLength(2));
      expect(find.text('מותר לפי המידע שנקלט'), findsOneWidget);
    });

    testWidgets('when a photo cannot help, none is asked for', (tester) async {
      await _checkSign(tester, [uncertainAnswer()]);

      expect(find.text('אין מספיק מידע לקביעה'), findsOneWidget);
      expect(find.byKey(const Key('add-photo')), findsNothing);
      expect(find.byKey(const Key('answer-same-zone')), findsNothing);
    });

    testWidgets('"בדיקה חדשה" starts without the old photo', (tester) async {
      await _checkSign(tester, [uncertainAnswer()]);
      await _tap(tester, 'new-check');

      expect(find.byKey(const Key('sign-photo')), findsNothing);
      expect(_checkEnabled(tester), isFalse);
    });
  });

  group('US-14 · technical problems', () {
    testWidgets('the photo stays, and "נסה שוב" sends it again', (
      tester,
    ) async {
      final service = await _checkSign(tester, [
        TimeoutException('no network'),
        signAnswer(),
      ]);
      expect(
        find.textContaining('לא הצלחנו לבדוק את השלט כרגע'),
        findsOneWidget,
      );
      expect(find.byType(SignResultScreen), findsNothing);
      expect(find.byKey(const Key('sign-photo')), findsOneWidget);

      expect(find.text('נסה שוב'), findsOneWidget);
      await _tap(tester, 'check-sign');

      expect(service.requests, hasLength(2));
      expect(service.requests.last['images'], service.requests.first['images']);
      expect(find.byType(SignResultScreen), findsOneWidget);
    });

    testWidgets('no camera access: an explanation, settings and the gallery', (
      tester,
    ) async {
      var settingsOpened = 0;
      final photos = FakePhotoService([PhotoProblem.accessDenied, tinyJpeg]);
      await tester.pumpWidget(
        _app(
          SignCheckScreen(
            service: FakeSignCheckService([signAnswer()]),
            photoService: photos,
            onOpenAppSettings: () => settingsOpened++,
          ),
        ),
      );
      await _tap(tester, 'take-photo');
      expect(find.textContaining('אין גישה למצלמה'), findsOneWidget);

      await tester.tap(find.text('פתח הגדרות'));
      expect(settingsOpened, 1);

      await _tap(tester, 'pick-photo');
      expect(photos.sources.last, PhotoSource.gallery);
      expect(find.byKey(const Key('sign-photo')), findsOneWidget);
    });

    testWidgets('going back from the camera changes nothing', (tester) async {
      await tester.pumpWidget(
        _app(
          SignCheckScreen(
            service: FakeSignCheckService([signAnswer()]),
            photoService: FakePhotoService([null]),
          ),
        ),
      );
      await _tap(tester, 'take-photo');

      expect(find.text('צלמו את שלט החניה'), findsOneWidget);
      expect(_checkEnabled(tester), isFalse);
    });
  });

  testWidgets('NFR-9: large text on a small screen does not overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final service = FakeSignCheckService([
      uncertainAnswer(
        code: 'permit_zone_unknown',
        action: 'answer_permit',
        zone: '3',
      ),
    ]);
    await tester.pumpWidget(
      _app(
        SignCheckScreen(service: service, photoService: FakePhotoService()),
        textScale: 1.6,
      ),
    );
    await _tap(tester, 'take-photo');
    await _tap(tester, 'check-sign');

    expect(find.byType(SignResultScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('the button on the main screen', () {
    Future<FakeReportsService> pumpHome(
      WidgetTester tester,
      LocationResult location,
    ) async {
      final reports = FakeReportsService(
        reports: [NearbyReport(report: makeReport(), distanceMeters: 50)],
      );
      await tester.pumpWidget(
        _app(
          HomeScreen(
            config: const AppConfig(
              supabaseUrl: 'https://example.supabase.co',
              supabaseKey: 'public-key',
            ),
            locationService: FakeLocationService([location]),
            reportsService: reports,
            showMapTiles: false,
            serverClock: serverClockAt(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      return reports;
    }

    testWidgets('FR-34: a check does not reload or change the reports', (
      tester,
    ) async {
      final reports = await pumpHome(
        tester,
        const LocationResult.success(LatLng(32.7, 35.5), 10),
      );
      final callsBefore = reports.calls;

      await tester.tap(find.byKey(const Key('sign-check-button')));
      await tester.pumpAndSettle();
      expect(find.byType(SignCheckScreen), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      expect(find.byType(HomeScreen), findsOneWidget);
      expect(reports.calls, callsBefore);
    });

    testWidgets('it works without a location too', (tester) async {
      await pumpHome(
        tester,
        const LocationResult.failure(LocationIssue.permissionDenied),
      );

      await tester.tap(find.byKey(const Key('sign-check-button')));
      await tester.pumpAndSettle();

      expect(find.byType(SignCheckScreen), findsOneWidget);
    });
  });
}
