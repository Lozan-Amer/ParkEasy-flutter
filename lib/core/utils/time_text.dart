import '../../models/parking_report.dart';

/// Hebrew texts for times shown in the list and the details (FR-8, FR-13).
/// Pure functions, so the wording is unit-tested in one place.
class TimeText {
  /// The times line of a report in the list and the same-point chooser:
  /// "דווח לפני 5 דקות · מתפנה בעוד 10 דקות". [now] is the server's time
  /// (ServerClock). Without it only the clock time of the expected
  /// departure is shown, so a wrong phone clock never shows a wrong age.
  static String reportTimes(ParkingReport report, DateTime? now) {
    if (now == null) {
      return 'זמן פינוי צפוי ${clock(report.expectedDepartureAt)}';
    }
    return '${reportedAgo(report.minutesSinceReported(now: now))} · '
        '${departure(report.minutesUntilDeparture(now: now))}';
  }

  TimeText._();

  /// "דווח עכשיו", "דווח לפני דקה", "דווח לפני 5 דקות", "דווח לפני שעה".
  static String reportedAgo(int minutes) {
    if (minutes <= 0) return 'דווח עכשיו';
    return 'דווח לפני ${_amount(minutes)}';
  }

  /// When the spot is expected to be free, relative to now.
  /// [minutesLeft] may be negative when the expected time has passed.
  static String departure(int minutesLeft) {
    if (minutesLeft > 0) return 'מתפנה בעוד ${_amount(minutesLeft)}';
    if (minutesLeft == 0) return 'מתפנה עכשיו';
    return 'זמן הפינוי הצפוי עבר לפני ${_amount(-minutesLeft)}';
  }

  /// Clock time "14:05" (24 hours, as used in Israel).
  static String clock(DateTime time) {
    final local = time.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.hour)}:${two(local.minute)}';
  }

  static String _amount(int minutes) {
    if (minutes == 1) return 'דקה';
    if (minutes < 60) return '$minutes דקות';
    final hours = minutes ~/ 60;
    if (hours == 1) return 'שעה';
    if (hours == 2) return 'שעתיים';
    return '$hours שעות';
  }
}
