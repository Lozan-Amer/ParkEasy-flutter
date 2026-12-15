import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:parkeasy_app/core/utils/time_text.dart';
import 'package:parkeasy_app/features/details/report_details_service.dart';
import 'package:parkeasy_app/features/list/nearby_list_panel.dart';
import 'package:parkeasy_app/features/navigation/navigation_service.dart';

import '../../helpers/test_data.dart';

// Unit tests of feature 3: times, the list order, the reporter name and
// the navigation links (FR-8, FR-13, FR-14).

void main() {
  group('TimeText (FR-8, FR-13)', () {
    test('time since the report', () {
      expect(TimeText.reportedAgo(0), 'דווח עכשיו');
      expect(TimeText.reportedAgo(1), 'דווח לפני דקה');
      expect(TimeText.reportedAgo(7), 'דווח לפני 7 דקות');
      expect(TimeText.reportedAgo(65), 'דווח לפני שעה');
      expect(TimeText.reportedAgo(130), 'דווח לפני שעתיים');
    });

    test('expected departure, before and after it', () {
      expect(TimeText.departure(4), 'מתפנה בעוד 4 דקות');
      expect(TimeText.departure(1), 'מתפנה בעוד דקה');
      expect(TimeText.departure(0), 'מתפנה עכשיו');
      expect(TimeText.departure(-3), 'זמן הפינוי הצפוי עבר לפני 3 דקות');
    });

    test('clock time is HH:MM', () {
      expect(TimeText.clock(DateTime(2026, 12, 13, 9, 5)), '09:05');
    });
  });

  test('departure = report time + departure minutes', () {
    final report = makeReport(
      createdAgo: const Duration(minutes: 3),
      departureMinutes: 10,
    );
    final now = report.createdAt.add(const Duration(minutes: 3));
    expect(report.minutesUntilDeparture(now: now), 7);
    expect(
      report.minutesUntilDeparture(
        now: report.createdAt.add(const Duration(minutes: 12)),
      ),
      -2,
    );
  });

  test('the list is sorted from the reference point, nearest first', () {
    const reference = LatLng(32.0, 34.8);
    final far = makeReport(id: 'far', latitude: 32.01, longitude: 34.8);
    final near = makeReport(id: 'near', latitude: 32.001, longitude: 34.8);
    final listed = ListedReport.sortByDistance([far, near], reference);
    expect(listed.map((l) => l.report.id), ['near', 'far']);
    expect(listed.first.distanceMeters, closeTo(111, 2));
  });

  test('reporter name never shows an email address (NFR-7)', () {
    expect(ReporterInfo.safeName('ghazal'), 'ghazal');
    expect(ReporterInfo.safeName('  '), ReporterInfo.fallbackName);
    expect(ReporterInfo.safeName(null), ReporterInfo.fallbackName);
    expect(ReporterInfo.safeName('me@mail.com'), ReporterInfo.fallbackName);
  });

  group('NavigationService (FR-14)', () {
    test('app and web links carry the spot as the destination', () {
      expect(
        NavigationService.appUri(
          NavigationApp.waze,
          32.0853,
          34.7818,
        ).toString(),
        'waze://?ll=32.085300,34.781800&navigate=yes',
      );
      expect(
        NavigationService.appUri(
          NavigationApp.googleMaps,
          32.0853,
          34.7818,
        ).toString(),
        'google.navigation:q=32.085300,34.781800&mode=d',
      );
      expect(
        NavigationService.webUri(
          NavigationApp.waze,
          32.0853,
          34.7818,
        ).toString(),
        'https://waze.com/ul?ll=32.085300,34.781800&navigate=yes',
      );
      expect(
        NavigationService.webUri(
          NavigationApp.googleMaps,
          32.0853,
          34.7818,
        ).toString(),
        'https://www.google.com/maps/dir/?api=1&destination=32.085300,34.781800&travelmode=driving',
      );
    });

    test('installed app opens the app', () async {
      final tried = <Uri>[];
      final service = NavigationService(
        launcher: (uri) async {
          tried.add(uri);
          return true;
        },
      );
      expect(
        await service.navigate(NavigationApp.waze, 32, 34),
        NavigationOutcome.openedApp,
      );
      expect(tried.single.scheme, 'waze');
    });

    test('in a browser the web link opens directly, never waze://', () async {
      final tried = <Uri>[];
      final service = NavigationService(
        isWeb: true,
        launcher: (uri) async {
          tried.add(uri);
          return true;
        },
      );
      expect(
        await service.navigate(NavigationApp.waze, 32, 34),
        NavigationOutcome.openedBrowser,
      );
      expect(tried.single.scheme, 'https');
      expect(tried.single.host, 'waze.com');
    });

    test('app not installed: the browser opens instead', () async {
      final tried = <Uri>[];
      final service = NavigationService(
        launcher: (uri) async {
          tried.add(uri);
          return uri.scheme == 'https';
        },
      );
      expect(
        await service.navigate(NavigationApp.waze, 32, 34),
        NavigationOutcome.openedBrowser,
      );
      expect(tried.map((u) => u.scheme), ['waze', 'https']);
    });

    test('nothing can open (also when the platform throws): failed', () async {
      final service = NavigationService(
        launcher: (uri) async => uri.scheme == 'https'
            ? false
            : throw PlatformException(code: 'ACTIVITY_NOT_FOUND'),
      );
      expect(
        await service.navigate(NavigationApp.googleMaps, 32, 34),
        NavigationOutcome.failed,
      );
    });
  });
}
