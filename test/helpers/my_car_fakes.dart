import 'dart:async';
import 'dart:typed_data';

import 'package:parkeasy_app/features/my_car/my_car_service.dart';

import 'sign_check_fakes.dart' show tinyJpeg;

// Fake for feature 8 ("הרכב שלי"). No network: the service's logic runs for
// real on a fake table and a fake photo storage.

class FakeMyCarService extends MyCarService {
  FakeMyCarService({this.row, Set<String>? photos}) : photos = photos ?? {};

  /// A saved row with a photo.
  factory FakeMyCarService.withCar({String? note = 'קומה 2'}) =>
      FakeMyCarService(
        row: {
          'latitude': 32.7,
          'longitude': 35.5,
          'note': note,
          'photo_path': 'me/old.jpg',
          'updated_at': '2026-12-28T12:00:00Z',
        },
        photos: {'me/old.jpg'},
      );

  Map<String, dynamic>? row;
  final Set<String> photos;
  String? userId = 'me';
  bool offline = false;
  bool failUpsert = false;
  bool failRemovePhoto = false;
  int upserts = 0;

  /// Set to make saving wait (double taps).
  Completer<void>? pending;

  void _network() {
    if (offline) throw TimeoutException('no network');
  }

  @override
  String? get currentUserId => userId;

  @override
  Future<Map<String, dynamic>?> fetchRow(String userId) async {
    _network();
    return row;
  }

  @override
  Future<Map<String, dynamic>> upsertRow(Map<String, dynamic> values) async {
    upserts++;
    if (pending != null) await pending!.future;
    _network();
    if (failUpsert) throw TimeoutException('no answer');
    return row = {
      for (final key in ['latitude', 'longitude', 'note', 'photo_path'])
        key: values[key],
      'updated_at': '2026-12-29T10:00:00Z',
    };
  }

  @override
  Future<void> deleteRow(String userId) async {
    _network();
    row = null;
  }

  @override
  Future<void> uploadPhoto(String path, Uint8List jpeg) async {
    _network();
    photos.add(path);
  }

  @override
  Future<void> removePhoto(String path) async {
    _network();
    if (failRemovePhoto) throw TimeoutException('no answer');
    photos.remove(path);
  }

  @override
  Future<Uint8List> downloadPhoto(String path) async {
    _network();
    return tinyJpeg;
  }
}
