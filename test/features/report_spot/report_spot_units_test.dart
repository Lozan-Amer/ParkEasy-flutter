import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:parkeasy_app/core/time/server_clock.dart';
import 'package:parkeasy_app/features/report_spot/report_spot_rules.dart';
import 'package:parkeasy_app/features/report_spot/report_spot_service.dart';
import 'package:parkeasy_app/features/report_spot/report_spot_settings.dart';
import 'package:parkeasy_app/models/parking_report.dart';

import '../../helpers/report_spot_fakes.dart';
import '../../helpers/test_data.dart';

// Unit tests of feature 5 (FR-10 to FR-12): the rules and the service.

const _here = LatLng(32.0, 34.8);

/// About 55 m north of [_here].
const _near = LatLng(32.0005, 34.8);

/// About 220 m north of [_here].
const _far = LatLng(32.002, 34.8);

ServerClock _clockAt(DateTime time) {
  return ServerClock(elapsed: () => Duration.zero)..record(time);
}

void main() {
  group('ReportSpotRules', () {
    test('FR-11: expiry is the departure time plus the grace window G', () {
      final now = DateTime.utc(2026, 12, 15, 10);
      expect(
        ReportSpotRules.expiresAt(serverNow: now, departureMinutes: 5),
        now.add(const Duration(minutes: 5 + ReportSpotSettings.graceMinutes)),
      );
      expect(
        ReportSpotRules.expiresAt(serverNow: now, departureMinutes: 60),
        DateTime.utc(2026, 12, 15, 11, 10),
      );
    });

    test('FR-12: accuracy up to A meters is accepted, unknown is not', () {
      expect(ReportSpotRules.isAccurateEnough(12), isTrue);
      expect(ReportSpotRules.isAccurateEnough(50), isTrue);
      expect(ReportSpotRules.isAccurateEnough(50.1), isFalse);
      expect(ReportSpotRules.isAccurateEnough(null), isFalse);
    });

    test('FR-12: an own active report closer than R meters is a duplicate', () {
      final near = makeReport(latitude: _near.latitude, longitude: 34.8);
      final far = makeReport(latitude: _far.latitude, longitude: 34.8);

      expect(ReportSpotRules.hasActiveReportNearby(_here, [near]), isTrue);
      expect(ReportSpotRules.hasActiveReportNearby(_here, [far]), isFalse);
      expect(ReportSpotRules.hasActiveReportNearby(_here, const []), isFalse);
    });

    test('the note is trimmed, cut to 200 characters, or null when empty', () {
      expect(ReportSpotRules.cleanNote('   '), isNull);
      expect(ReportSpotRules.cleanNote(null), isNull);
      expect(ReportSpotRules.cleanNote('  ליד הכניסה  '), 'ליד הכניסה');
      expect(ReportSpotRules.cleanNote('א' * 250), hasLength(200));
    });
  });

  group('ReportSpotService.createReport', () {
    test(
      'saves the chosen values with the expiry by the server time',
      () async {
        final now = DateTime.utc(2026, 12, 15, 10);
        final service = FakeReportSpotService(serverClock: _clockAt(now));

        await service.createReport(
          position: _here,
          accuracyMeters: 10,
          departureMinutes: 15,
          paymentType: PaymentType.metered,
          note: ' ליד הבניין ',
        );

        final row = service.inserted.single;
        expect(row['user_id'], 'me');
        expect(row['latitude'], _here.latitude);
        expect(row['longitude'], _here.longitude);
        expect(row['payment_type'], 'metered');
        expect(row['duration_minutes'], 15);
        expect(row['note'], 'ליד הבניין');
        expect(row['expires_at'], '2026-12-15T10:25:00.000Z');
      },
    );

    test('server time unknown: expires_at is left to the database', () async {
      final service = FakeReportSpotService(
        serverClock: ServerClock(elapsed: () => Duration.zero),
      );

      await service.createReport(
        position: _here,
        accuracyMeters: 10,
        departureMinutes: 5,
        paymentType: PaymentType.free,
      );

      expect(service.inserted.single.containsKey('expires_at'), isFalse);
    });

    Future<ReportSpotProblem?> problemOf(
      FakeReportSpotService service, {
      double? accuracy = 10,
    }) async {
      try {
        await service.createReport(
          position: _here,
          accuracyMeters: accuracy,
          departureMinutes: 5,
          paymentType: PaymentType.free,
        );
        return null;
      } on ReportSpotException catch (error) {
        return error.problem;
      }
    }

    test(
      'FR-12: an inaccurate position is refused and nothing is saved',
      () async {
        final service = FakeReportSpotService();

        expect(
          await problemOf(service, accuracy: 80),
          ReportSpotProblem.lowAccuracy,
        );
        expect(service.inserted, isEmpty);
      },
    );

    test('FR-12: an own active report nearby is refused', () async {
      final service = FakeReportSpotService(
        myActiveReports: [
          makeReport(latitude: _near.latitude, longitude: 34.8, userId: 'me'),
        ],
      );

      expect(await problemOf(service), ReportSpotProblem.duplicateNearby);
      expect(service.inserted, isEmpty);
    });

    test('an own active report far away does not block', () async {
      final service = FakeReportSpotService(
        myActiveReports: [
          makeReport(latitude: _far.latitude, longitude: 34.8, userId: 'me'),
        ],
      );

      expect(await problemOf(service), isNull);
      expect(service.inserted, hasLength(1));
    });

    test('no logged-in user and no network give their own problems', () async {
      expect(
        await problemOf(FakeReportSpotService(userId: null)),
        ReportSpotProblem.notLoggedIn,
      );
      expect(
        await problemOf(FakeReportSpotService(failNetwork: true)),
        ReportSpotProblem.network,
      );
    });
  });
}
