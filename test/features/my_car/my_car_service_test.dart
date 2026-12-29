import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:parkeasy_app/features/my_car/my_car_service.dart';
import 'package:parkeasy_app/features/my_car/parked_car.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/my_car_fakes.dart';
import '../../helpers/sign_check_fakes.dart' show tinyJpeg;

// Unit tests of feature 8: saving, replacing, deleting and the phone's copy.

const _here = LatLng(32.1, 34.8);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('FR-21: saves the position, a clean note and the photo', () async {
    final service = FakeMyCarService();

    final car = await service.save(
      position: _here,
      note: '  ליד העמוד  ',
      photo: tinyJpeg,
    );

    expect(car.position, _here);
    expect(car.note, 'ליד העמוד');
    // The photo is in the driver's own folder, as the storage rules demand.
    expect(car.photoPath, startsWith('me/'));
    expect(service.photos, {car.photoPath});
  });

  test('an empty note and no photo are saved as nothing', () async {
    final car = await FakeMyCarService().save(position: _here, note: '  ');

    expect(car.note, isNull);
    expect(car.photoPath, isNull);
  });

  test('US-9: saving again keeps one car, without the old photo', () async {
    final service = FakeMyCarService.withCar();

    final car = await service.save(position: _here);

    expect(service.row!['latitude'], _here.latitude);
    expect(car.note, isNull);
    expect(service.photos, isEmpty);
  });

  test('a failed save keeps the old car and removes the new photo', () async {
    final service = FakeMyCarService.withCar()..failUpsert = true;

    await expectLater(
      service.save(position: _here, photo: tinyJpeg),
      throwsA(isA<MyCarException>()),
    );

    expect(service.row!['photo_path'], 'me/old.jpg');
    expect(service.photos, {'me/old.jpg'});
  });

  test('FR-22: deleting removes the row, the photo and the copy', () async {
    final service = FakeMyCarService.withCar();
    final car = (await service.load()).car!;

    await service.delete(car);

    expect(service.row, isNull);
    expect(service.photos, isEmpty);
    service.offline = true;
    await expectLater(service.load(), throwsA(isA<MyCarException>()));
  });

  test('when the photo cannot be deleted, the row stays for a retry', () async {
    final service = FakeMyCarService.withCar()..failRemovePhoto = true;
    final car = (await service.load()).car!;

    await expectLater(service.delete(car), throwsA(isA<MyCarException>()));

    expect(service.row, isNotNull);
  });

  group('NFR-14 · without internet', () {
    test('the last saved car comes from the phone', () async {
      final service = FakeMyCarService();
      await service.save(position: _here, note: 'קומה 3');
      service.offline = true;

      final snapshot = await service.load();

      expect(snapshot.offline, isTrue);
      expect(snapshot.car!.position, _here);
      expect(snapshot.car!.note, 'קומה 3');
    });

    test('another account on the same phone does not see it', () async {
      final service = FakeMyCarService();
      await service.save(position: _here);
      service
        ..offline = true
        ..userId = 'someone-else';

      await expectLater(service.load(), throwsA(isA<MyCarException>()));
    });

    test('a damaged copy is ignored', () async {
      SharedPreferences.setMockInitialValues({'my_car_me': '{broken'});

      await expectLater(
        (FakeMyCarService()..offline = true).load(),
        throwsA(isA<MyCarException>()),
      );
    });
  });

  test('without a logged-in driver nothing is read or saved', () async {
    final service = FakeMyCarService()..userId = null;

    await expectLater(service.load(), throwsA(isA<MyCarException>()));
    await expectLater(
      service.save(position: _here),
      throwsA(isA<MyCarException>()),
    );
    expect(service.upserts, 0);
  });

  test('the saved time is written for today and for another day', () {
    final saved = DateTime(2026, 12, 28, 9, 5);

    expect(
      ParkedCar.savedText(saved, now: DateTime(2026, 12, 28, 20)),
      'נשמר היום ב־09:05',
    );
    expect(
      ParkedCar.savedText(saved, now: DateTime(2026, 12, 29, 8)),
      'נשמר ב־28.12 בשעה 09:05',
    );
  });
}
