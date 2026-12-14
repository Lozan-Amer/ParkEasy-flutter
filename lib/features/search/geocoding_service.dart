import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'place_result.dart';
import 'search_settings.dart';

/// Thrown when the search service cannot answer (no network, timeout,
/// server error or too many requests). The screen then shows
/// "החיפוש לא זמין כרגע" and the map keeps working.
class SearchUnavailableException implements Exception {
  const SearchUnavailableException(this.cause);

  final Object cause;

  @override
  String toString() => 'SearchUnavailableException: $cause';
}

/// Turns an address or place name into places on the map (FR-6).
///
/// Only the text the driver typed is sent: no location, no account
/// details (privacy). Results are limited to Israel and in Hebrew.
class GeocodingService {
  GeocodingService({http.Client? client, Duration Function()? elapsed})
    : _client = client ?? http.Client(),
      _elapsed = elapsed ?? _stopwatch();

  final http.Client _client;

  /// Time since the service was created, from a MONOTONIC timer (a
  /// [Stopwatch]): it keeps counting at the same rate when the phone's
  /// clock is changed, so moving the clock back cannot freeze the search.
  final Duration Function() _elapsed;

  static Duration Function() _stopwatch() {
    final stopwatch = Stopwatch()..start();
    return () => stopwatch.elapsed;
  }

  /// Answers already received in this session (the policy asks for caching).
  final Map<String, List<PlaceResult>> _cache = {};
  Duration? _lastRequestAt;

  /// Cleans the typed text: trims, joins spaces, cuts very long input.
  static String normalize(String query) {
    final cleaned = query.trim().replaceAll(RegExp(r'\s+'), ' ');
    return cleaned.length > SearchSettings.maxQueryLength
        ? cleaned.substring(0, SearchSettings.maxQueryLength)
        : cleaned;
  }

  /// True when [query] is long enough to be sent.
  static bool canSearch(String query) =>
      normalize(query).length >= SearchSettings.minQueryLength;

  /// Up to [SearchSettings.maxResults] places for [query]; an empty list
  /// means "not found". Throws [SearchUnavailableException] on failure.
  Future<List<PlaceResult>> search(String query) async {
    final text = normalize(query);
    if (text.length < SearchSettings.minQueryLength) return const [];

    final cached = _cache[text];
    if (cached != null) return cached;

    await _waitForRateLimit();

    final uri = Uri.parse(SearchSettings.serviceUrl).replace(
      queryParameters: {
        'q': text,
        'format': 'jsonv2',
        'limit': '${SearchSettings.maxResults}',
        'countrycodes': SearchSettings.countryCodes,
        'accept-language': SearchSettings.language,
      },
    );

    final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: {
              'User-Agent': SearchSettings.userAgent,
              'Accept': 'application/json',
            },
          )
          .timeout(SearchSettings.requestTimeout);
    } on TimeoutException catch (error) {
      throw SearchUnavailableException(error);
    } catch (error) {
      // No network, DNS failure, connection closed...
      throw SearchUnavailableException(error);
    }

    if (response.statusCode != 200) {
      throw SearchUnavailableException('HTTP ${response.statusCode}');
    }

    final List<PlaceResult> results;
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! List) throw const FormatException('not a list');
      results = [
        for (final item in decoded)
          if (item is Map<String, dynamic>) PlaceResult.fromJson(item),
      ].whereType<PlaceResult>().toList(growable: false);
    } on FormatException catch (error) {
      throw SearchUnavailableException(error);
    }

    _cache[text] = results;
    return results;
  }

  /// Keeps at least one second between requests (service policy).
  ///
  /// The wait is measured with the monotonic timer and is never longer than
  /// [SearchSettings.minTimeBetweenRequests], so a search always ends within
  /// that second plus [SearchSettings.requestTimeout].
  Future<void> _waitForRateLimit() async {
    final last = _lastRequestAt;
    if (last != null) {
      final gap = SearchSettings.minTimeBetweenRequests;
      final passed = _elapsed() - last;
      final wait = passed.isNegative ? gap : gap - passed;
      if (wait > Duration.zero) {
        await Future<void>.delayed(wait > gap ? gap : wait);
      }
    }
    _lastRequestAt = _elapsed();
  }
}
