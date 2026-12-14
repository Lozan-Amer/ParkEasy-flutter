import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

/// Parking type of a report (column `payment_type` in `parking_spots`).
/// Each value knows its database text, its Hebrew label and its map color.
enum PaymentType {
  free('free', 'חינם', AppColors.parkingFree),
  metered('metered', 'כחול־לבן', AppColors.parkingMetered),
  paidLot('paid_lot', 'חניון בתשלום', AppColors.parkingPaidLot),
  private('private', 'חניון פרטי', AppColors.parkingPrivate);

  const PaymentType(this.dbValue, this.label, this.color);

  /// Value stored in the database.
  final String dbValue;

  /// Hebrew text shown to the user (NFR-9: type is shown as text too).
  final String label;

  /// Marker color on the map.
  final Color color;

  /// Converts a database value to the enum. Unknown values fall back to
  /// [PaymentType.free] so one bad row cannot crash the app.
  static PaymentType fromDb(String? value) {
    return PaymentType.values.firstWhere(
      (type) => type.dbValue == value,
      orElse: () => PaymentType.free,
    );
  }
}

/// One parking report (entity ParkingReport in the PRD, table
/// `parking_spots` in the prototype's Supabase database).
class ParkingReport {
  const ParkingReport({
    required this.id,
    required this.userId,
    required this.latitude,
    required this.longitude,
    required this.paymentType,
    required this.departureMinutes,
    required this.status,
    required this.createdAt,
    required this.expiresAt,
    this.note,
  });

  /// Status value the prototype database uses for an active report.
  /// (The PRD calls this state "פעיל" / active.)
  static const String activeStatus = 'available';

  /// Columns to request from Supabase, so every query asks for the same data.
  static const String selectColumns =
      'id, user_id, latitude, longitude, note, payment_type, '
      'duration_minutes, status, created_at, expires_at';

  final String id;
  final String userId;
  final double latitude;
  final double longitude;
  final String? note;
  final PaymentType paymentType;

  /// Expected departure time chosen by the reporter (1–60 minutes).
  /// Stored in the column `duration_minutes`.
  final int departureMinutes;

  final String status;
  final DateTime createdAt;
  final DateTime expiresAt;

  /// Builds a report from one row returned by Supabase.
  factory ParkingReport.fromMap(Map<String, dynamic> map) {
    return ParkingReport(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      latitude: (map['latitude'] as num).toDouble(),
      longitude: (map['longitude'] as num).toDouble(),
      note: map['note'] as String?,
      paymentType: PaymentType.fromDb(map['payment_type'] as String?),
      departureMinutes: (map['duration_minutes'] as num?)?.toInt() ?? 0,
      status: map['status'] as String,
      createdAt: DateTime.parse(map['created_at'] as String),
      expiresAt: DateTime.parse(map['expires_at'] as String),
    );
  }

  /// A report is shown to searchers only while it is active and not expired.
  ///
  /// [now] is the SERVER's current time (ServerClock, NFR-11), never the
  /// phone's. At the exact expiry time the report is no longer active, as
  /// in the database filter `expires_at > now()`. When the server time is
  /// unknown ([now] is null), only the status is checked: the report came
  /// from the server's own filter, and the screens ask the server again.
  bool isActive({required DateTime? now}) {
    if (status != activeStatus) return false;
    return now == null || expiresAt.isAfter(now);
  }

  /// When the reporter expected to leave: created time + departure minutes.
  DateTime get expectedDepartureAt =>
      createdAt.add(Duration(minutes: departureMinutes));

  /// Whole minutes until the expected departure (negative when it passed).
  /// [now] is the server's current time, as in [isActive].
  int minutesUntilDeparture({required DateTime now}) {
    final seconds = expectedDepartureAt.difference(now).inSeconds;
    // Round toward "later" for the future, "earlier" for the past.
    return seconds >= 0 ? (seconds / 60).ceil() : -((-seconds) / 60).floor();
  }

  /// Whole minutes since the report was created ("דווח לפני X דקות").
  int minutesSinceReported({required DateTime now}) {
    final minutes = now.difference(createdAt).inMinutes;
    return minutes < 0 ? 0 : minutes;
  }
}
