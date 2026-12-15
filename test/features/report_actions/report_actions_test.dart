import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parkeasy_app/core/theme/app_theme.dart';
import 'package:parkeasy_app/features/report_actions/report_actions_bar.dart';
import 'package:parkeasy_app/features/report_actions/report_actions_service.dart';
import 'package:parkeasy_app/models/parking_report.dart';

import '../../helpers/report_actions_fakes.dart';
import '../../helpers/test_data.dart';

// Tests of feature 6: "נתפסה" (FR-15) and "בטל דיווח" (FR-26), the
// service logic and the buttons in S-5, with a fake database row.

final _others = makeReport(id: 'r1', userId: 'someone-else');
final _mine = makeReport(id: 'r2', userId: 'me');

/// Shows the bar; counts how many times it asked to close the sheet.
Future<List<int>> _pump(
  WidgetTester tester,
  FakeReportActionsService service,
  ParkingReport report, {
  Size size = const Size(400, 800),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final closed = <int>[];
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
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ReportActionsBar(
            report: report,
            service: service,
            onReportInactive: () => closed.add(1),
          ),
        ),
      ),
    ),
  );
  return closed;
}

void main() {
  group('ReportActionsService · "נתפסה" (FR-15)', () {
    test('an active report of another driver becomes taken', () async {
      final service = FakeReportActionsService();

      expect(await service.markTaken(_others), ReportActionOutcome.done);
      expect(service.status, ReportActionsService.takenStatus);
    });

    test('the reporter can also mark the own report as taken', () async {
      final service = FakeReportActionsService();

      expect(await service.markTaken(_mine), ReportActionOutcome.done);
    });

    test('someone was faster: nothing is changed and no error', () async {
      final service = FakeReportActionsService(
        status: ReportActionsService.takenStatus,
      );

      expect(
        await service.markTaken(_others),
        ReportActionOutcome.alreadyInactive,
      );
      expect(service.markTakenCalls, 0);
    });

    test('the server refused the change: reported as not allowed', () async {
      final service = FakeReportActionsService(serverAllowsTaken: false);

      expect(await service.markTaken(_others), ReportActionOutcome.notAllowed);
      expect(service.status, ParkingReport.activeStatus);
    });

    test('no network throws ReportActionException', () {
      final service = FakeReportActionsService(failNetwork: true);

      expect(service.markTaken(_others), throwsA(isA<ReportActionException>()));
    });
  });

  group('ReportActionsService · cancel (FR-26)', () {
    test('only the reporter can cancel', () async {
      final service = FakeReportActionsService();

      expect(service.canCancel(_mine), isTrue);
      expect(service.canCancel(_others), isFalse);
      expect(
        await service.cancelMyReport(_others),
        ReportActionOutcome.notAllowed,
      );
      expect(service.cancelCalls, 0);
    });

    test('nobody logged in cannot cancel', () {
      final service = FakeReportActionsService(userId: null);

      expect(service.canCancel(_mine), isFalse);
    });

    test('an own active report becomes cancelled', () async {
      final service = FakeReportActionsService();

      expect(await service.cancelMyReport(_mine), ReportActionOutcome.done);
      expect(service.status, ReportActionsService.cancelledStatus);
    });

    test('a report that was already taken cannot be cancelled', () async {
      final service = FakeReportActionsService(
        status: ReportActionsService.takenStatus,
      );

      expect(
        await service.cancelMyReport(_mine),
        ReportActionOutcome.alreadyInactive,
      );
      expect(service.status, ReportActionsService.takenStatus);
    });
  });

  group('S-5 · action buttons', () {
    testWidgets('another driver\'s report: "נתפסה" only', (tester) async {
      await _pump(tester, FakeReportActionsService(), _others);

      expect(find.text('נתפסה'), findsOneWidget);
      expect(find.text('בטל דיווח'), findsNothing);
    });

    testWidgets('my report: "נתפסה" and "בטל דיווח"', (tester) async {
      await _pump(tester, FakeReportActionsService(), _mine);

      expect(find.text('נתפסה'), findsOneWidget);
      expect(find.text('בטל דיווח'), findsOneWidget);
    });

    testWidgets('"נתפסה" saves, thanks the driver and closes the sheet', (
      tester,
    ) async {
      final service = FakeReportActionsService();
      final closed = await _pump(tester, service, _others);

      await tester.tap(find.byKey(const Key('mark-taken')));
      await tester.pumpAndSettle();

      expect(service.status, ReportActionsService.takenStatus);
      expect(find.text('סומן שהחניה נתפסה. תודה!'), findsOneWidget);
      expect(closed, hasLength(1));
    });

    testWidgets('someone was faster: message, and the sheet closes', (
      tester,
    ) async {
      final service = FakeReportActionsService(
        status: ReportActionsService.takenStatus,
      );
      final closed = await _pump(tester, service, _others);

      await tester.tap(find.byKey(const Key('mark-taken')));
      await tester.pumpAndSettle();

      expect(find.text('הדיווח כבר אינו פעיל.'), findsOneWidget);
      expect(closed, hasLength(1));
    });

    testWidgets('no network: message, sheet stays open, can try again', (
      tester,
    ) async {
      final service = FakeReportActionsService(failNetwork: true);
      final closed = await _pump(tester, service, _others);

      await tester.tap(find.byKey(const Key('mark-taken')));
      await tester.pumpAndSettle();

      expect(find.textContaining('הפעולה לא נשמרה'), findsOneWidget);
      expect(closed, isEmpty);

      service.failNetwork = false;
      await tester.tap(find.byKey(const Key('mark-taken')));
      await tester.pumpAndSettle();
      expect(closed, hasLength(1));
    });

    testWidgets('the server refused: message, and the sheet stays open', (
      tester,
    ) async {
      final service = FakeReportActionsService(serverAllowsTaken: false);
      final closed = await _pump(tester, service, _others);

      await tester.tap(find.byKey(const Key('mark-taken')));
      await tester.pumpAndSettle();

      expect(find.textContaining('השרת לא אישר'), findsOneWidget);
      expect(closed, isEmpty);
    });

    testWidgets(
      'while waiting the buttons are disabled: a double tap sends once',
      (tester) async {
        final service = FakeReportActionsService()..pending = Completer<void>();
        await _pump(tester, service, _others);

        await tester.tap(find.byKey(const Key('mark-taken')));
        await tester.pump();
        await tester.pump();
        await tester.tap(
          find.byKey(const Key('mark-taken')),
          warnIfMissed: false,
        );
        await tester.pump();

        expect(service.markTakenCalls, 1);
        service.pending!.complete();
        await tester.pumpAndSettle();
      },
    );

    testWidgets('"בטל דיווח" asks first; "חזרה" changes nothing', (
      tester,
    ) async {
      final service = FakeReportActionsService();
      final closed = await _pump(tester, service, _mine);

      await tester.tap(find.byKey(const Key('cancel-report')));
      await tester.pumpAndSettle();
      expect(find.text('לבטל את הדיווח?'), findsOneWidget);
      await tester.tap(find.text('חזרה'));
      await tester.pumpAndSettle();

      expect(service.cancelCalls, 0);
      expect(closed, isEmpty);
    });

    testWidgets('confirming cancels the report and closes the sheet', (
      tester,
    ) async {
      final service = FakeReportActionsService();
      final closed = await _pump(tester, service, _mine);

      await tester.tap(find.byKey(const Key('cancel-report')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-cancel-report')));
      await tester.pumpAndSettle();

      expect(service.status, ReportActionsService.cancelledStatus);
      expect(find.text('הדיווח בוטל.'), findsOneWidget);
      expect(closed, hasLength(1));
    });

    testWidgets('NFR-9 · 320×568 with text at 200%: the buttons fit', (
      tester,
    ) async {
      await _pump(
        tester,
        FakeReportActionsService(),
        _mine,
        size: const Size(320, 568),
        textScale: 2,
      );

      expect(tester.takeException(), isNull);
    });
  });
}
