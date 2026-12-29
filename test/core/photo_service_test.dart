import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:parkeasy_app/core/media/photo_service.dart';

// Preparing a photo for upload: small, upright and without metadata.

void main() {
  test('NFR-18: the metadata is removed', () {
    final photo = img.Image(width: 40, height: 20);
    photo.exif.imageIfd['Make'] = 'SecretCamera';
    photo.exif.gpsIfd['GPSLatitudeRef'] = 'N';
    final original = img.encodeJpg(photo);
    expect(String.fromCharCodes(original), contains('SecretCamera'));

    final prepared = PhotoService.prepareJpeg(original)!;

    expect(String.fromCharCodes(prepared), isNot(contains('SecretCamera')));
    expect(String.fromCharCodes(prepared), isNot(contains('Exif')));
  });

  test('a large photo gets smaller and keeps its proportions', () {
    final original = img.encodeJpg(img.Image(width: 3200, height: 1600));

    final prepared = img.decodeJpg(PhotoService.prepareJpeg(original)!)!;

    expect(prepared.width, PhotoService.maxSide);
    expect(prepared.height, PhotoService.maxSide ~/ 2);
  });

  test('a sideways photo is turned upright', () {
    final photo = img.Image(width: 40, height: 20)..exif.imageIfd.orientation = 6;

    final prepared = img.decodeJpg(
      PhotoService.prepareJpeg(img.encodeJpg(photo))!,
    )!;

    expect((prepared.width, prepared.height), (20, 40));
  });

  test('a file that is not a photo is refused', () {
    expect(PhotoService.prepareJpeg(Uint8List.fromList([1, 2, 3])), isNull);
  });
}
