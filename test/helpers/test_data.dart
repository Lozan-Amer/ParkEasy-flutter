import 'package:parkeasy_app/models/parking_report.dart';

/// Builds a report for tests. By default it is active for another 10 min.
/// Times are relative to [now] (the server's time in the test), or to the
/// test machine's time.
ParkingReport makeReport({
  String id = 'r1',
  double latitude = 32.7,
  double longitude = 35.5,
  PaymentType paymentType = PaymentType.free,
  String status = ParkingReport.activeStatus,
  Duration expiresIn = const Duration(minutes: 10),
  Duration createdAgo = const Duration(minutes: 3),
  int departureMinutes = 5,
  String? note,
  String userId = 'reporter',
  DateTime? now,
}) {
  now ??= DateTime.now();
  return ParkingReport(
    id: id,
    userId: userId,
    latitude: latitude,
    longitude: longitude,
    paymentType: paymentType,
    departureMinutes: departureMinutes,
    note: note,
    status: status,
    createdAt: now.subtract(createdAgo),
    expiresAt: now.add(expiresIn),
  );
}
