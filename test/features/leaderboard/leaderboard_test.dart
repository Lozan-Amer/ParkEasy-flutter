import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:parkeasy_app/core/config/app_config.dart';
import 'package:parkeasy_app/core/theme/app_theme.dart';
import 'package:parkeasy_app/features/home/home_screen.dart';
import 'package:parkeasy_app/features/leaderboard/leaderboard.dart';
import 'package:parkeasy_app/features/leaderboard/leaderboard_screen.dart';
import 'package:parkeasy_app/features/leaderboard/leaderboard_service.dart';
import 'package:parkeasy_app/features/map/location_service.dart';

import '../../helpers/fakes.dart';
import '../../helpers/leaderboard_fakes.dart';

// Tests of feature 9: score, leaderboard and display name.

final _profile = FakeLeaderboardService.profile;

/// Three drivers; "me" is second.
FakeLeaderboardService _three() => FakeLeaderboardService([
  _profile('me', 'דנה', 20),
  _profile('a', 'יואב', 50),
  _profile('b', 'נועה', 10),
]);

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
  FakeLeaderboardService service, {
  double textScale = 1,
}) async {
  await tester.pumpWidget(
    _app(LeaderboardScreen(service: service), textScale: textScale),
  );
  await tester.pumpAndSettle();
}

Future<void> _saveName(WidgetTester tester, String name) async {
  await tester.tap(find.byKey(const Key('edit-name')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('display-name-field')), name);
  await tester.tap(find.byKey(const Key('save-name')));
  await tester.pumpAndSettle();
}

void main() {
  group('the board', () {
    test('FR-19: sorted by score, and my row is marked', () async {
      final board = await _three().load();

      expect(board.entries.map((e) => e.displayName), ['יואב', 'דנה', 'נועה']);
      expect(board.entries.map((e) => e.rank), [1, 2, 3]);
      expect(board.entries.where((e) => e.isMe).single.displayName, 'דנה');
    });

    test('equal scores share a place', () async {
      final board = await FakeLeaderboardService([
        _profile('a', 'א', 30),
        _profile('b', 'ב', 20),
        _profile('me', 'ג', 20),
        _profile('d', 'ד', 10),
      ]).load();

      expect(board.entries.map((e) => e.rank), [1, 2, 2, 4]);
      expect(board.myRank, 2);
    });

    test('only 20 drivers, but my own place is still known', () async {
      final board = await FakeLeaderboardService([
        for (var i = 0; i < 25; i++) _profile('d$i', 'נהג $i', 1000 - i * 10),
        _profile('me', 'דנה', 10),
      ]).load();

      expect(board.entries, hasLength(20));
      expect(board.entries.any((e) => e.isMe), isFalse);
      expect(board.myRank, 26);
    });

    test('without points or without a profile I have no place', () async {
      final noPoints = await FakeLeaderboardService([
        _profile('me', 'דנה', 0),
      ]).load();
      final noProfile = await FakeLeaderboardService([]).load();

      expect(noPoints.entries, isEmpty);
      expect(noPoints.myRank, isNull);
      expect(noProfile.myScore, 0);
    });

    test('NFR-7: an email address is never shown as a name', () async {
      final board = await FakeLeaderboardService([
        _profile('a', 'someone@example.com', 30),
      ]).load();

      expect(board.entries.single.displayName, 'נהג ParkEasy');
    });

    test('without a logged-in driver the board is not loaded', () async {
      await expectLater(
        (_three()..userId = null).load(),
        throwsA(isA<LeaderboardException>()),
      );
    });
  });

  test('FR-25: which names are allowed', () {
    expect(validateDisplayName('  דנה '), isNull);
    expect(validateDisplayName(' א '), isNotNull);
    expect(validateDisplayName('א' * 31), isNotNull);
    expect(validateDisplayName('a@b.com'), contains('מייל'));
  });

  group('S-9', () {
    testWidgets('FR-18: shows my score, my place and the list', (tester) async {
      await _open(tester, _three());

      expect(find.text('20 נקודות'), findsOneWidget);
      expect(find.text('מקום 2 בקהילה'), findsOneWidget);
      expect(find.text('דנה (אני)'), findsOneWidget);
      expect(find.byKey(const Key('my-row')), findsOneWidget);
    });

    testWidgets('an empty board explains itself', (tester) async {
      await _open(tester, FakeLeaderboardService([]));

      expect(find.textContaining('עוד אין נהגים'), findsOneWidget);
      expect(find.text('עוד אין לך מקום בלוח.'), findsOneWidget);
    });

    testWidgets('a failed load offers another try', (tester) async {
      final service = _three()..offline = true;
      await _open(tester, service);
      expect(find.textContaining('לא הצלחנו לטעון'), findsOneWidget);

      service.offline = false;
      await tester.tap(find.text('נסה שוב'));
      await tester.pumpAndSettle();

      expect(find.text('יואב'), findsOneWidget);
    });

    testWidgets('a failed refresh keeps the board on the screen', (
      tester,
    ) async {
      final service = _three();
      await _open(tester, service);
      service.offline = true;

      await tester.fling(find.text('יואב'), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();

      expect(find.textContaining('הלוח לא התעדכן'), findsOneWidget);
      expect(find.text('יואב'), findsOneWidget);
    });

    testWidgets('FR-25: a new name is saved and shown', (tester) async {
      await _open(tester, _three());

      await _saveName(tester, '  דנה לוי ');

      expect(find.text('דנה לוי (אני)'), findsOneWidget);
      expect(find.text('השם עודכן.'), findsOneWidget);
    });

    testWidgets('a bad name is not sent', (tester) async {
      final service = _three();
      await _open(tester, service);

      await _saveName(tester, 'a@b.com');

      expect(find.textContaining('אי אפשר לכתוב בו מייל'), findsOneWidget);
      expect(service.nameUpdates, 0);
    });

    testWidgets('when the name is refused there is no success message', (
      tester,
    ) async {
      await _open(tester, _three()..refuseName = true);

      await _saveName(tester, 'דנה לוי');

      expect(find.textContaining('השם לא נשמר'), findsOneWidget);
      expect(find.text('השם עודכן.'), findsNothing);
    });

    testWidgets('NFR-9: large text on a small screen does not overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await _open(tester, _three(), textScale: 1.6);

      expect(tester.takeException(), isNull);
    });

    testWidgets('the main screen opens it, also on a small screen', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(
          HomeScreen(
            config: const AppConfig(
              supabaseUrl: 'https://example.supabase.co',
              supabaseKey: 'public-key',
            ),
            locationService: FakeLocationService([
              const LocationResult.success(LatLng(32.1, 34.8), 10),
            ]),
            reportsService: FakeReportsService(),
            showMapTiles: false,
            serverClock: serverClockAt(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.byTooltip('לוח מובילים'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
