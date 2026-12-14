import 'dart:io' show HttpDate, HttpException;

import 'package:http/http.dart' as http;

/// Returns how much time has passed since some fixed moment, from a clock
/// that only moves forward (see [ServerClock]).
typedef ElapsedSource = Duration Function();

/// The current time on the server, for deciding whether a report expired
/// (NFR-11, feature 1 AC-13).
///
/// The phone's clock is never used for this. Instead, every response from
/// Supabase carries the server's time in its HTTP `Date` header. The clock
/// remembers the latest one, together with a reading of a monotonic timer
/// (a [Stopwatch]), and adds the time that passed since then. A monotonic
/// timer keeps counting at the same rate when the user or the network
/// changes the phone's clock, so the result stays correct.
///
/// Accuracy: `Date` has whole seconds, and the response needs time to
/// travel to the phone, so this clock is BEHIND the server by less than one
/// second plus that one-way network delay (more on a slow network), and
/// never ahead. A report therefore never disappears before it expired; it
/// goes at the first 30-second check after its expiry.
///
/// The monotonic timer stops while the phone sleeps, so the screens fetch
/// from the server again when the app returns to the foreground, and any
/// new response sets the time again.
class ServerClock {
  ServerClock({ElapsedSource? elapsed}) : _elapsed = elapsed ?? _stopwatch();

  /// The clock used by the app. Tests create their own.
  static final ServerClock instance = ServerClock();

  final ElapsedSource _elapsed;
  DateTime? _serverTime;
  Duration _elapsedAtServerTime = Duration.zero;

  static ElapsedSource _stopwatch() {
    final stopwatch = Stopwatch()..start();
    return () => stopwatch.elapsed;
  }

  /// True once a server time was received.
  bool get isKnown => _serverTime != null;

  /// The server's current time (UTC), or null when no server time was
  /// received yet. Callers must then rely on the server's own filter, and
  /// never fall back to the phone's clock.
  DateTime? now() {
    final serverTime = _serverTime;
    if (serverTime == null) return null;
    return serverTime.add(_elapsed() - _elapsedAtServerTime);
  }

  /// Records [serverTime], the time the server reported just now.
  void record(DateTime serverTime) {
    _serverTime = serverTime.toUtc();
    _elapsedAtServerTime = _elapsed();
  }

  /// Records the time from an HTTP `Date` header. Returns false, and keeps
  /// the previous time, when the header is missing or not a valid date.
  bool recordHttpDate(String? header) {
    if (header == null) return false;
    try {
      record(HttpDate.parse(header));
      return true;
    } on FormatException {
      return false;
    } on HttpException catch (_) {
      return false;
    }
  }
}

/// An HTTP client for Supabase that passes each request on unchanged and
/// gives the `Date` header of every response to a [ServerClock].
class ServerTimeHttpClient extends http.BaseClient {
  ServerTimeHttpClient(this._clock, {http.Client? inner})
    : _inner = inner ?? http.Client();

  final ServerClock _clock;
  final http.Client _inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final response = await _inner.send(request);
    _clock.recordHttpDate(response.headers['date']);
    return response;
  }

  @override
  void close() => _inner.close();
}
