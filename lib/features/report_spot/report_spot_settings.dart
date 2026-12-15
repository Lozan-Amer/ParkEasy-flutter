/// Numbers that control reporting a free spot (feature 5, FR-10 to FR-12).
/// They are the PRD's parameters G, A and R, kept in one place.
class ReportSpotSettings {
  ReportSpotSettings._(); // Only static members; never instantiated.

  /// G: grace minutes added to the expected departure time (FR-11).
  /// How long S-4 waits for a fresh position before it falls back to the
  /// position the map already shows.
  static const Duration locationWait = Duration(seconds: 10);

  static const int graceMinutes = 10;

  /// A: the location must be at least this accurate to report (FR-12).
  static const double maxAccuracyMeters = 50;

  /// R: one driver cannot have two active reports closer than this (FR-12).
  static const double duplicateRadiusMeters = 100;

  /// Choices for "in how many minutes will the spot be free" (FR-10).
  static const List<int> departureOptions = [1, 5, 10, 15, 30, 60];

  /// Selected when the screen opens, so a report takes two taps.
  static const int defaultDepartureMinutes = 5;

  /// Longest note the driver can add.
  static const int maxNoteLength = 200;

  /// Points the server gives the reporter for a new report.
  static const int pointsPerReport = 10;

  /// How long to wait for the server before showing an error.
  static const Duration requestTimeout = Duration(seconds: 12);
}
