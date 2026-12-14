/// Fixed values of the destination search (feature 2, FR-6), in one place
/// so they match the numbers written in the feature PRD.
class SearchSettings {
  SearchSettings._();

  /// Address search service: OpenStreetMap's Nominatim (same map data as
  /// the tiles; no API key). Usage policy, which this app follows:
  /// https://operations.osmfoundation.org/policies/nominatim/
  ///  * search only when the driver presses "חפש" (no search-as-you-type),
  ///  * at most 1 request per second,
  ///  * a User-Agent that names the app,
  ///  * answers are cached, so the same search is not sent twice.
  /// The address can be replaced at build time (--dart-define), so the
  /// service can be switched without changing the code.
  static const String serviceUrl = String.fromEnvironment(
    'GEOCODING_URL',
    defaultValue: 'https://nominatim.openstreetmap.org/search',
  );

  /// Names the app to the search service, as its policy requires.
  static const String userAgent =
      'ParkEasy/1.0 (student course project; com.parkeasy.parkeasy_app)';

  /// Results are limited to Israel and returned in Hebrew.
  static const String countryCodes = 'il';
  static const String language = 'he';

  /// How many results are shown.
  static const int maxResults = 5;

  /// Shortest search text that is sent (2 letters, e.g. "חי").
  static const int minQueryLength = 2;

  /// Longest search text that is sent.
  static const int maxQueryLength = 120;

  /// After this time without an answer, "החיפוש לא זמין כרגע" is shown.
  static const Duration requestTimeout = Duration(seconds: 10);

  /// The service allows at most one request per second.
  static const Duration minTimeBetweenRequests = Duration(seconds: 1);

  /// Radius choices around a destination, in meters. 2 km is the default,
  /// the same as around the driver's location.
  static const List<double> radiusChoicesMeters = [1000, 2000, 5000];
  static const double defaultRadiusMeters = 2000;

  /// Map zoom when centered on a destination: a little wider than the
  /// street zoom, so the reports around it fit on the screen.
  static const double destinationZoom = 15;
}
