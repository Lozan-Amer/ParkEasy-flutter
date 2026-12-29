import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'parked_car.dart';

/// Thrown when the server could not be reached or refused. The screen then
/// shows a message and keeps what the driver typed.
class MyCarException implements Exception {
  const MyCarException(this.cause);

  final Object cause;

  @override
  String toString() => 'MyCarException: $cause';
}

/// The answer of [MyCarService.load].
class MyCarSnapshot {
  const MyCarSnapshot(this.car, {this.offline = false});

  final ParkedCar? car;

  /// True when the server did not answer and this is the phone's copy.
  final bool offline;
}

/// Saves, reads and deletes the driver's parked car (FR-21, FR-22).
///
/// The server is the source of truth. A copy without the photo is kept on
/// the phone, so the driver can find the car without internet, for example
/// in an underground car park (NFR-14).
class MyCarService {
  MyCarService({this.client});

  static const String table = 'parked_cars';
  static const String bucket = 'parked-cars';
  static const int maxNoteLength = 200;
  static const Duration requestTimeout = Duration(seconds: 12);

  /// A photo needs more time on a mobile network.
  static const Duration photoTimeout = Duration(seconds: 30);

  /// Can be passed in tests; when null the app's Supabase client is used.
  final SupabaseClient? client;

  SupabaseClient get _supabase => client ?? Supabase.instance.client;

  // ---- Calls to Supabase, one each. Tests replace only these. ----

  String? get currentUserId => _supabase.auth.currentUser?.id;

  Future<Map<String, dynamic>?> fetchRow(String userId) => _supabase
      .from(table)
      .select(ParkedCar.selectColumns)
      .eq('user_id', userId)
      .maybeSingle()
      .timeout(requestTimeout);

  /// One row per driver: saving again replaces it (`user_id` is unique).
  Future<Map<String, dynamic>> upsertRow(Map<String, dynamic> values) =>
      _supabase
          .from(table)
          .upsert(values, onConflict: 'user_id')
          .select(ParkedCar.selectColumns)
          .single()
          .timeout(requestTimeout);

  Future<void> deleteRow(String userId) => _supabase
      .from(table)
      .delete()
      .eq('user_id', userId)
      .timeout(requestTimeout);

  Future<void> uploadPhoto(String path, Uint8List jpeg) => _supabase.storage
      .from(bucket)
      .uploadBinary(
        path,
        jpeg,
        fileOptions: const FileOptions(contentType: 'image/jpeg'),
      )
      .timeout(photoTimeout);

  Future<void> removePhoto(String path) =>
      _supabase.storage.from(bucket).remove([path]).timeout(requestTimeout);

  Future<Uint8List> downloadPhoto(String path) =>
      _supabase.storage.from(bucket).download(path).timeout(photoTimeout);

  // ---- What the screen uses ----

  /// The saved car, or null when there is none. Without a connection it
  /// returns the phone's copy; it throws only when there is no copy either.
  Future<MyCarSnapshot> load() async {
    final userId = _requireUser();
    try {
      final row = await fetchRow(userId);
      final car = row == null ? null : ParkedCar.fromMap(row);
      await _writeCopy(userId, car);
      return MyCarSnapshot(car);
    } catch (error) {
      final copy = await _readCopy(userId);
      if (copy == null) throw MyCarException(error);
      return MyCarSnapshot(copy, offline: true);
    }
  }

  /// Saves the car at [position]. The previous place, note and photo are
  /// replaced, because they belong to the previous parking.
  Future<ParkedCar> save({
    required LatLng position,
    String? note,
    Uint8List? photo,
  }) async {
    final userId = _requireUser();
    String? newPath;
    try {
      final oldPath = (await fetchRow(userId))?['photo_path'] as String?;
      if (photo != null) {
        // The storage rules allow a driver only their own folder.
        final path = '$userId/${DateTime.now().microsecondsSinceEpoch}.jpg';
        await uploadPhoto(path, photo);
        newPath = path;
      }
      final cleanNote = note?.trim() ?? '';
      final car = ParkedCar.fromMap(
        await upsertRow({
          'user_id': userId,
          'latitude': position.latitude,
          'longitude': position.longitude,
          'note': cleanNote.isEmpty ? null : cleanNote,
          'photo_path': newPath,
          // The database's own time, so the phone's clock does not matter.
          'updated_at': 'now',
        }),
      );
      // Only after the new row is safe. A failure here leaves a private
      // file that nothing points to, so the save still succeeded.
      if (oldPath != null) await _removeQuietly(oldPath);
      await _writeCopy(userId, car);
      return car;
    } catch (error) {
      if (newPath != null) await _removeQuietly(newPath);
      throw MyCarException(error);
    }
  }

  /// Deletes the place and the photo. The photo goes first: if it fails,
  /// the row still points to it, and the driver can simply try again.
  Future<void> delete(ParkedCar car) async {
    final userId = _requireUser();
    try {
      final path = car.photoPath;
      if (path != null) await removePhoto(path);
      await deleteRow(userId);
      await _writeCopy(userId, null);
    } catch (error) {
      throw MyCarException(error);
    }
  }

  /// The photo, or null when it cannot be loaded right now.
  Future<Uint8List?> loadPhoto(ParkedCar car) async {
    final path = car.photoPath;
    if (path == null) return null;
    try {
      return await downloadPhoto(path);
    } catch (_) {
      return null;
    }
  }

  String _requireUser() {
    final userId = currentUserId;
    if (userId == null) throw const MyCarException('not logged in');
    return userId;
  }

  Future<void> _removeQuietly(String path) async {
    try {
      await removePhoto(path);
    } catch (_) {
      // Explained where it is called.
    }
  }

  // ---- The copy on the phone, separate for each account ----

  static String _copyKey(String userId) => 'my_car_$userId';

  Future<ParkedCar?> _readCopy(String userId) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final text = preferences.getString(_copyKey(userId));
      if (text == null) return null;
      return ParkedCar.fromMap(jsonDecode(text) as Map<String, dynamic>);
    } catch (_) {
      return null; // a damaged copy is the same as no copy
    }
  }

  Future<void> _writeCopy(String userId, ParkedCar? car) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      if (car == null) {
        await preferences.remove(_copyKey(userId));
      } else {
        await preferences.setString(
          _copyKey(userId),
          jsonEncode(car.toMap()),
        );
      }
    } catch (_) {
      // The copy is an extra: the server already has the car.
    }
  }
}
