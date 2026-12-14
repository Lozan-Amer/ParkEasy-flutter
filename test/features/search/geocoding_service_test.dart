import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parkeasy_app/features/search/geocoding_service.dart';
import 'package:parkeasy_app/features/search/search_settings.dart';

// Unit tests of the search service with a fake HTTP client: no real
// network. They check what is sent (privacy, the service policy) and how
// every kind of answer is handled (FR-6).

const _oneResult = [
  {
    'lat': '32.0776',
    'lon': '34.7740',
    'name': '',
    'display_name': '50, דיזנגוף, תל אביב-יפו, ישראל',
  },
];

http.Response _json(Object body, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  test('sends only the typed text, limited to Israel, in Hebrew, with the app name', () async {
    late http.Request sent;
    final service = GeocodingService(
      client: MockClient((request) async {
        sent = request;
        return _json(_oneResult);
      }),
    );

    final results = await service.search('  דיזנגוף   50 ');

    expect(results.single.title, 'דיזנגוף 50');
    expect(sent.url.queryParameters, {
      'q': 'דיזנגוף 50',
      'format': 'jsonv2',
      'limit': '${SearchSettings.maxResults}',
      'countrycodes': 'il',
      'accept-language': 'he',
    });
    expect(sent.headers['User-Agent'], SearchSettings.userAgent);
  });

  test('empty or too-short text sends no request', () async {
    var requests = 0;
    final service = GeocodingService(
      client: MockClient((_) async {
        requests++;
        return _json(_oneResult);
      }),
    );
    expect(await service.search(''), isEmpty);
    expect(await service.search('   '), isEmpty);
    expect(await service.search('א'), isEmpty);
    expect(requests, 0);
  });

  test('an empty answer means "not found" (empty list, no error)', () async {
    final service = GeocodingService(
      client: MockClient((_) async => _json([])),
    );
    expect(await service.search('קקקקק'), isEmpty);
  });

  test(
    'the same search is answered from the cache, without a new request',
    () async {
      var requests = 0;
      final service = GeocodingService(
        client: MockClient((_) async {
          requests++;
          return _json(_oneResult);
        }),
      );
      await service.search('דיזנגוף 50');
      await service.search('דיזנגוף  50 ');
      expect(requests, 1);
    },
  );

  group('service failures become SearchUnavailableException', () {
    final failures = <String, MockClient>{
      'server error 500': MockClient((_) async => http.Response('', 500)),
      'too many requests 429': MockClient((_) async => http.Response('', 429)),
      'no network': MockClient(
        (_) async => throw http.ClientException('offline'),
      ),
      'broken JSON': MockClient((_) async => http.Response('<html>', 200)),
      'JSON that is not a list': MockClient((_) async => _json({'error': 'x'})),
    };
    failures.forEach((name, client) {
      test(name, () async {
        final service = GeocodingService(client: client);
        await expectLater(
          service.search('חיפה'),
          throwsA(isA<SearchUnavailableException>()),
        );
      });
    });

    testWidgets(
      'no answer within ${SearchSettings.requestTimeout.inSeconds} s',
      (tester) async {
        final never = Completer<http.Response>();
        final service = GeocodingService(
          client: MockClient((_) => never.future),
        );
        Object? error;
        service.search('חיפה').catchError((Object e) {
          error = e;
          return const <Never>[];
        });
        await tester.pump(
          SearchSettings.requestTimeout - const Duration(milliseconds: 100),
        );
        expect(error, isNull);
        await tester.pump(const Duration(milliseconds: 200));
        expect(error, isA<SearchUnavailableException>());
      },
    );
  });

  testWidgets('keeps at least 1 second between requests (service policy)', (
    tester,
  ) async {
    var elapsed = const Duration(seconds: 5);
    var requests = 0;
    final service = GeocodingService(
      elapsed: () => elapsed,
      client: MockClient((_) async {
        requests++;
        return _json(_oneResult);
      }),
    );

    await service.search('חיפה');
    expect(requests, 1);

    elapsed += const Duration(milliseconds: 200);
    final second = service.search('עכו');
    await tester.pump(const Duration(milliseconds: 700));
    expect(requests, 1, reason: 'still inside the 1-second gap');
    elapsed += const Duration(milliseconds: 800);
    await tester.pump(const Duration(milliseconds: 150));
    await second;
    expect(requests, 2);
  });

  group('the phone clock changes during search (monotonic timer)', () {
    GeocodingService makeService() =>
        GeocodingService(client: MockClient((_) async => _json(_oneResult)));

    testWidgets('the default timer is monotonic: a second search waits '
        'at most 1 second, never the size of a clock jump', (tester) async {
      // Real stopwatch, fake async time: the wait is computed from the
      // stopwatch only, so no value of the phone clock can enlarge it.
      final service = makeService();
      await tester.runAsync(() => service.search('חיפה'));
      final watch = Stopwatch()..start();
      await tester.runAsync(() => service.search('עכו'));
      expect(watch.elapsed, lessThan(const Duration(milliseconds: 1500)));
    });

    testWidgets('timer reading BEFORE the last request (clock moved back): '
        'waits 1 second, not longer', (tester) async {
      var elapsed = const Duration(hours: 1);
      var requests = 0;
      final service = GeocodingService(
        elapsed: () => elapsed,
        client: MockClient((_) async {
          requests++;
          return _json(_oneResult);
        }),
      );
      await service.search('חיפה');
      elapsed = Duration.zero; // an impossible backward reading
      final second = service.search('עכו');
      await tester.pump(const Duration(milliseconds: 900));
      expect(requests, 1, reason: 'the 1-second rule still holds');
      await tester.pump(const Duration(milliseconds: 150));
      await second;
      expect(requests, 2, reason: 'and the search is not frozen');
    });

    testWidgets('more than 1 second on the timer: sent at once, whatever '
        'the phone clock shows', (tester) async {
      var elapsed = Duration.zero;
      var requests = 0;
      final service = GeocodingService(
        elapsed: () => elapsed,
        client: MockClient((_) async {
          requests++;
          return _json(_oneResult);
        }),
      );
      await service.search('חיפה');
      elapsed += const Duration(seconds: 3);
      await service.search('עכו');
      expect(requests, 2);
    });

    testWidgets('a search never stays loading: it ends within 1 s + 10 s', (
      tester,
    ) async {
      var elapsed = Duration.zero;
      final service = GeocodingService(
        elapsed: () => elapsed,
        // The second request never answers.
        client: MockClient((request) {
          if (request.url.queryParameters['q'] == 'חיפה') {
            return Future.value(_json(_oneResult));
          }
          return Completer<http.Response>().future;
        }),
      );
      await service.search('חיפה');
      Object? error;
      service
          .search('עכו')
          .then(
            (_) {},
            onError: (Object e) {
              error = e;
            },
          );
      await tester.pump(
        SearchSettings.minTimeBetweenRequests + SearchSettings.requestTimeout,
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(error, isA<SearchUnavailableException>());
    });
  });
}
