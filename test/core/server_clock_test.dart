import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parkeasy_app/core/time/server_clock.dart';
import 'package:parkeasy_app/core/utils/time_text.dart';

import '../helpers/test_data.dart';

// Unit tests of the server clock (NFR-11, feature 1 AC-13): expiry is
// decided by the server's time plus a monotonic timer, never by the
// phone's clock.

/// A monotonic timer the test moves by hand.
class _FakeTimer {
  Duration elapsed = Duration.zero;
  Duration call() => elapsed;
}

final _server = DateTime.utc(2026, 12, 14, 10, 0, 0);

void main() {
  group('ServerClock', () {
    test('no server time yet: unknown, never the phone time', () {
      final clock = ServerClock(elapsed: _FakeTimer().call);
      expect(clock.isKnown, isFalse);
      expect(clock.now(), isNull);
    });

    test('moves only with the monotonic timer after a server time', () {
      final timer = _FakeTimer();
      final clock = ServerClock(elapsed: timer.call);
      timer.elapsed = const Duration(minutes: 7); // app already running
      clock.record(_server);
      expect(clock.now(), _server);
      timer.elapsed = const Duration(minutes: 7, seconds: 45);
      expect(clock.now(), _server.add(const Duration(seconds: 45)));
    });

    for (final skew in const [Duration(hours: 2), Duration(hours: -2)]) {
      final label = skew.isNegative ? 'behind' : 'ahead';
      test('phone clock $label of the server: server time is used', () {
        // The server's time is 2 hours away from this machine's clock.
        final serverTime = DateTime.now().toUtc().subtract(skew);
        final timer = _FakeTimer();
        final clock = ServerClock(elapsed: timer.call)..record(serverTime);
        timer.elapsed = const Duration(seconds: 30);
        expect(clock.now(), serverTime.add(const Duration(seconds: 30)));
      });
    }

    test('a new server time replaces the old one (renewed by each answer)', () {
      final timer = _FakeTimer();
      final clock = ServerClock(elapsed: timer.call)..record(_server);
      timer.elapsed = const Duration(minutes: 10);
      final later = _server.add(const Duration(minutes: 30)); // after sleep
      clock.record(later);
      timer.elapsed = const Duration(minutes: 11);
      expect(clock.now(), later.add(const Duration(minutes: 1)));
    });

    test(
      'the default timer is a stopwatch, independent of the phone clock',
      () async {
        final clock = ServerClock()..record(_server);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        final passed = clock.now()!.difference(_server);
        expect(passed, greaterThanOrEqualTo(const Duration(milliseconds: 20)));
        expect(passed, lessThan(const Duration(seconds: 5)));
      },
    );

    test('HTTP Date header: read, and a bad or missing one is ignored', () {
      final clock = ServerClock(elapsed: _FakeTimer().call);
      expect(clock.recordHttpDate('Mon, 14 Dec 2026 10:00:00 GMT'), isTrue);
      expect(clock.now(), _server);
      expect(clock.recordHttpDate(null), isFalse);
      expect(clock.recordHttpDate('yesterday'), isFalse);
      expect(clock.now(), _server); // the previous time is kept
    });
  });

  group('ServerTimeHttpClient', () {
    test(
      'every Supabase answer sets the clock; the answer is unchanged',
      () async {
        final clock = ServerClock(elapsed: _FakeTimer().call);
        final client = ServerTimeHttpClient(
          clock,
          inner: MockClient(
            (_) async => http.Response(
              '[]',
              200,
              headers: {'date': 'Mon, 14 Dec 2026 10:00:00 GMT'},
            ),
          ),
        );
        final answer = await client.get(
          Uri.parse('https://x.supabase.co/rest'),
        );
        expect(answer.body, '[]');
        expect(clock.now(), _server);
      },
    );

    test('an error answer still carries the server time', () async {
      final clock = ServerClock(elapsed: _FakeTimer().call);
      final client = ServerTimeHttpClient(
        clock,
        inner: MockClient(
          (_) async => http.Response(
            'error',
            500,
            headers: {'date': 'Mon, 14 Dec 2026 10:00:00 GMT'},
          ),
        ),
      );
      final answer = await client.get(Uri.parse('https://x.supabase.co/rest'));
      expect(answer.statusCode, 500);
      expect(clock.now(), _server);
    });

    test(
      'no network: the error reaches the caller, the clock is kept',
      () async {
        final timer = _FakeTimer();
        final clock = ServerClock(elapsed: timer.call)..record(_server);
        final client = ServerTimeHttpClient(
          clock,
          inner: MockClient(
            (_) async => throw const SocketException('offline'),
          ),
        );
        await expectLater(
          client.get(Uri.parse('https://x.supabase.co/rest')),
          throwsA(isA<SocketException>()),
        );
        timer.elapsed = const Duration(seconds: 5);
        expect(clock.now(), _server.add(const Duration(seconds: 5)));
      },
    );
  });

  group('expiry boundary (same rule as the database: expires_at > now)', () {
    final report = makeReport(now: _server); // expires at _server + 10 min
    final expiry = report.expiresAt;

    test('active one microsecond before the expiry time', () {
      expect(
        report.isActive(now: expiry.subtract(const Duration(microseconds: 1))),
        isTrue,
      );
    });

    test('not active exactly at the expiry time, nor after it', () {
      expect(report.isActive(now: expiry), isFalse);
      expect(
        report.isActive(now: expiry.add(const Duration(seconds: 1))),
        isFalse,
      );
    });

    test('server time unknown: only the status counts', () {
      expect(report.isActive(now: null), isTrue);
      final taken = makeReport(now: _server, status: 'taken');
      expect(taken.isActive(now: null), isFalse);
    });

    test('times text: server time, or only the clock time when unknown', () {
      final shown = makeReport(
        now: _server,
        createdAgo: const Duration(minutes: 4),
        departureMinutes: 10,
      );
      expect(
        TimeText.reportTimes(shown, _server),
        'דווח לפני 4 דקות · מתפנה בעוד 6 דקות',
      );
      expect(
        TimeText.reportTimes(shown, null),
        'זמן פינוי צפוי ${TimeText.clock(shown.expectedDepartureAt)}',
      );
    });
  });

  test(
    'expiry code never reads the phone clock (guards against regression)',
    () {
      const files = [
        'lib/models/parking_report.dart',
        'lib/core/utils/time_text.dart',
        'lib/features/home/home_screen.dart',
        'lib/features/list/nearby_list_panel.dart',
        'lib/features/map/widgets/same_point_chooser.dart',
        'lib/features/details/report_details_sheet.dart',
      ];
      for (final path in files) {
        expect(
          File(path).readAsStringSync().contains('DateTime.now'),
          isFalse,
          reason: path,
        );
      }
    },
  );
}
