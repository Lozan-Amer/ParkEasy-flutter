import 'package:latlong2/latlong.dart';

/// Where the driver parked (entity ParkedCar in the PRD, table
/// `parked_cars`). Each driver has one car at most, and only they can read
/// it: the database checks this for every request.
class ParkedCar {
  const ParkedCar({
    required this.position,
    required this.savedAt,
    this.note,
    this.photoPath,
  });

  static const String selectColumns =
      'latitude, longitude, note, photo_path, updated_at';

  final LatLng position;

  /// When the place was saved, by the server's clock.
  final DateTime savedAt;
  final String? note;

  /// The photo's place in the private storage, or null.
  final String? photoPath;

  /// Reads a database row, and also the copy kept on the phone.
  factory ParkedCar.fromMap(Map<String, dynamic> map) => ParkedCar(
    position: LatLng(
      (map['latitude'] as num).toDouble(),
      (map['longitude'] as num).toDouble(),
    ),
    note: map['note'] as String?,
    photoPath: map['photo_path'] as String?,
    savedAt: DateTime.parse(map['updated_at'] as String),
  );

  Map<String, dynamic> toMap() => {
    'latitude': position.latitude,
    'longitude': position.longitude,
    'note': note,
    'photo_path': photoPath,
    'updated_at': savedAt.toUtc().toIso8601String(),
  };

  /// "נשמר היום ב־14:05" or "נשמר ב־28.12 בשעה 14:05".
  static String savedText(DateTime savedAt, {required DateTime now}) {
    final saved = savedAt.toLocal();
    final today = now.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    final clock = '${two(saved.hour)}:${two(saved.minute)}';
    final sameDay =
        saved.year == today.year &&
        saved.month == today.month &&
        saved.day == today.day;
    return sameDay
        ? 'נשמר היום ב־$clock'
        : 'נשמר ב־${saved.day}.${saved.month} בשעה $clock';
  }
}
