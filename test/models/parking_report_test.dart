import 'package:flutter_test/flutter_test.dart';
import 'package:parkeasy_app/models/parking_report.dart';

void main() {
  // A row shaped like the prototype's `parking_spots` table.
  Map<String, dynamic> row({
    String status = 'available',
    String paymentType = 'metered',
    String expiresAt = '2026-12-13T10:15:00Z',
  }) {
    return {
      'id': 'r1',
      'user_id': 'u1',
      'latitude': 32.7,
      'longitude': 35.5,
      'note': 'ליד הבנק',
      'payment_type': paymentType,
      'duration_minutes': 5,
      'status': status,
      'created_at': '2026-12-13T10:00:00Z',
      'expires_at': expiresAt,
    };
  }

  final now = DateTime.parse('2026-12-13T10:14:00Z');

  test('fromMap reads every column', () {
    final report = ParkingReport.fromMap(row());

    expect(report.id, 'r1');
    expect(report.latitude, 32.7);
    expect(report.paymentType, PaymentType.metered);
    expect(report.paymentType.label, 'כחול־לבן');
    expect(report.departureMinutes, 5);
    expect(report.note, 'ליד הבנק');
  });

  test('an available report before expires_at is active', () {
    expect(ParkingReport.fromMap(row()).isActive(now: now), isTrue);
  });

  test('a report is not active after expires_at', () {
    final later = DateTime.parse('2026-12-13T10:15:00Z');
    expect(ParkingReport.fromMap(row()).isActive(now: later), isFalse);
  });

  test('a taken report is not active', () {
    expect(
      ParkingReport.fromMap(row(status: 'taken')).isActive(now: now),
      isFalse,
    );
  });

  test('minutesSinceReported counts whole minutes', () {
    expect(ParkingReport.fromMap(row()).minutesSinceReported(now: now), 14);
  });

  test('an unknown payment type does not crash', () {
    final report = ParkingReport.fromMap(row(paymentType: 'something_new'));
    expect(report.paymentType, PaymentType.free);
  });
}
