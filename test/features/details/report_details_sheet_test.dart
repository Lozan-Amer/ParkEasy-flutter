import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:parkeasy_app/core/theme/app_theme.dart';
import 'package:parkeasy_app/features/details/report_details_service.dart';
import 'package:parkeasy_app/features/details/report_details_sheet.dart';
import 'package:parkeasy_app/models/parking_report.dart';

import '../../helpers/fakes.dart';
import '../../helpers/test_data.dart';

// Widget tests of S-5 (report details, FR-13, US-5) and S-6 (choosing a
// navigation app, FR-14, US-6), with fake services.

const _reference = LatLng(32.0, 34.8);

ReportDetails _active({String? note = 'ליד הכניסה לבניין', int? score = 120}) =>
    ReportDetails.active(
      report: makeReport(
        latitude: 32.003,
        longitude: 34.8,
        paymentType: PaymentType.metered,
        createdAgo: const Duration(minutes: 4),
        departureMinutes: 10,
        note: note,
      ),
      reporter: ReporterInfo(displayName: 'דנה', score: score),
    );

/// Opens the sheet from a host screen; returns what the sheet returned.
Future<List<bool>> _open(
  WidgetTester tester,
  FakeDetailsService details, {
  List<Uri>? opened,
  bool Function(Uri)? installed,
  double textScale = 1,
}) async {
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
              await showReportDetails(
                context,
                reportId: 'r1',
                detailsService: details,
                navigationService: recordingNavigation(
                  opened ?? [],
                  installed: installed,
                ),
                serverClock: serverClockAt(),
                referencePoint: _reference,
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

void main() {
  testWidgets('shows every detail of FR-13', (tester) async {
    await _open(tester, FakeDetailsService(details: _active()));

    expect(find.text('כחול־לבן'), findsOneWidget);
    expect(find.text('דווח לפני 4 דקות'), findsOneWidget);
    expect(find.textContaining('מתפנה בעוד 6 דקות'), findsOneWidget);
    expect(find.textContaining('זמן פינוי צפוי'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^33[34] מ׳ ממך$')), findsOneWidget);
    expect(find.text('הערה: ליד הכניסה לבניין'), findsOneWidget);
    expect(find.text('דווח על ידי דנה · ניקוד 120'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'נווט'), findsOneWidget);
  });

  testWidgets('no note and no profile: clear wording, no empty fields', (
    tester,
  ) async {
    await _open(
      tester,
      FakeDetailsService(details: _active(note: '  ', score: null)),
    );
    expect(find.text('אין הערה'), findsOneWidget);
    expect(find.text('דווח על ידי דנה'), findsOneWidget);
  });

  testWidgets('loading failed: message and "טען שוב", no partial data', (
    tester,
  ) async {
    final details = FakeDetailsService(details: _active(), fail: true);
    await _open(tester, details);

    expect(find.text('לא הצלחנו לטעון את פרטי הדיווח'), findsOneWidget);
    expect(find.text('כחול־לבן'), findsNothing);
    expect(find.text('נווט'), findsNothing);

    details.fail = false;
    await tester.tap(find.text('טען שוב'));
    await tester.pumpAndSettle();
    expect(find.text('דווח לפני 4 דקות'), findsOneWidget);
    expect(details.fetchCalls, 2);
  });

  testWidgets('report no longer active when opened: message, "נווט" disabled', (
    tester,
  ) async {
    final returned = await _open(
      tester,
      FakeDetailsService(details: const ReportDetails.inactive()),
    );
    expect(find.text('הדיווח כבר אינו פעיל'), findsOneWidget);
    final navigate = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'נווט'),
    );
    expect(navigate.onPressed, isNull);

    await tester.tap(find.text('סגור'));
    await tester.pumpAndSettle();
    expect(returned, [true]); // the map reloads
  });

  testWidgets('taken or cancelled while open: changes within 30 s', (
    tester,
  ) async {
    final details = FakeDetailsService(details: _active());
    await _open(tester, details);
    expect(find.text('דווח לפני 4 דקות'), findsOneWidget);

    details.stillActive = false;
    await tester.pump(const Duration(seconds: 30));
    await tester.pump();
    expect(details.checkCalls, 1);
    expect(find.text('הדיווח כבר אינו פעיל'), findsOneWidget);
  });

  group('S-6 · choosing a navigation app', () {
    testWidgets('Waze opens with the spot as the destination', (tester) async {
      final opened = <Uri>[];
      await _open(
        tester,
        FakeDetailsService(details: _active()),
        opened: opened,
      );

      await tester.tap(find.text('נווט'));
      await tester.pumpAndSettle();
      expect(find.text('איך לנווט?'), findsOneWidget);
      await tester.tap(find.text('Waze'));
      await tester.pumpAndSettle();

      expect(
        opened.single.toString(),
        'waze://?ll=32.003000,34.800000&navigate=yes',
      );
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('app not installed: opens in the browser and says so', (
      tester,
    ) async {
      final opened = <Uri>[];
      await _open(
        tester,
        FakeDetailsService(details: _active()),
        opened: opened,
        installed: (uri) => uri.scheme == 'https',
      );
      await tester.tap(find.text('נווט'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Google Maps'));
      await tester.pump();

      await tester.pumpAndSettle();

      expect(opened.single.host, 'www.google.com');
      // A dialog, above S-5, so the driver sees it after the browser.
      expect(find.text('Google Maps לא מותקנת'), findsOneWidget);
      expect(
        find.text('הניווט נפתח בדפדפן. אפשר לנווט גם עם Waze.'),
        findsOneWidget,
      );
      await tester.tap(find.text('הבנתי'));
      await tester.pumpAndSettle();
      expect(find.text('Google Maps לא מותקנת'), findsNothing);
      expect(find.text('דווח לפני 4 דקות'), findsOneWidget); // still S-5
    });

    testWidgets('nothing opens: message suggests the other app', (
      tester,
    ) async {
      await _open(
        tester,
        FakeDetailsService(details: _active()),
        installed: (_) => false,
      );
      await tester.tap(find.text('נווט'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Waze'));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.text('לא הצלחנו לפתוח את Waze'), findsOneWidget);
      expect(find.text('נסו לנווט עם Google Maps.'), findsOneWidget);
    });

    testWidgets('the dialog offers the other app, once', (tester) async {
      final opened = <Uri>[];
      await _open(
        tester,
        FakeDetailsService(details: _active()),
        opened: opened,
        // Waze is not installed; Google Maps is.
        installed: (uri) => uri.scheme != 'waze',
      );
      await tester.tap(find.text('נווט'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Waze'));
      await tester.pumpAndSettle();
      expect(opened.single.host, 'waze.com'); // the browser

      await tester.tap(find.text('נווט עם Google Maps'));
      await tester.pumpAndSettle();
      expect(opened.last.scheme, 'google.navigation');
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('"ביטול" returns to S-5 and opens nothing', (tester) async {
      final opened = <Uri>[];
      await _open(
        tester,
        FakeDetailsService(details: _active()),
        opened: opened,
      );
      await tester.tap(find.text('נווט'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ביטול'));
      await tester.pumpAndSettle();

      expect(opened, isEmpty);
      expect(find.text('איך לנווט?'), findsNothing);
      expect(find.text('דווח לפני 4 דקות'), findsOneWidget); // still S-5
    });
  });

  testWidgets('NFR-9 · 320×568 with text at 200%: S-5 and S-6 fit', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await _open(tester, FakeDetailsService(details: _active()), textScale: 2);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('נווט'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('נווט'));
    await tester.pumpAndSettle();
    expect(find.text('איך לנווט?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
