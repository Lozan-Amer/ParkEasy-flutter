import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

/// Where a photo comes from.
enum PhotoSource { camera, gallery }

/// Why there is no photo.
enum PhotoProblem {
  /// The driver refused access to the camera or to the photos.
  accessDenied,

  /// The file could not be read, or the camera could not be opened.
  unavailable,
}

class PhotoException implements Exception {
  const PhotoException(this.problem);

  final PhotoProblem problem;

  @override
  String toString() => 'PhotoException: $problem';
}

/// Takes a photo or picks one from the gallery, and prepares it for upload.
///
/// The screens never call the `image_picker` package directly, so the tests
/// can replace this class. No storage permission is needed: Android and iOS
/// show their own camera and photo picker.
class PhotoService {
  PhotoService({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  /// The longest side of an uploaded photo, in pixels. Enough to read a
  /// sign, and small enough for a mobile network.
  static const int maxSide = 1600;

  /// Returns a small JPEG without metadata, or null when the driver went
  /// back without choosing.
  Future<Uint8List?> pick(PhotoSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source == PhotoSource.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        maxWidth: maxSide.toDouble(),
        maxHeight: maxSide.toDouble(),
        imageQuality: 85,
      );
      if (file == null) return null;
      // In the background, so the screen does not freeze.
      final jpeg = await compute(prepareJpeg, await file.readAsBytes());
      if (jpeg == null) throw const PhotoException(PhotoProblem.unavailable);
      return jpeg;
    } on PlatformException catch (error) {
      throw PhotoException(
        error.code.contains('denied')
            ? PhotoProblem.accessDenied
            : PhotoProblem.unavailable,
      );
    }
  }

  /// Turns the photo upright, makes it small, and removes its metadata,
  /// such as the GPS position and the time it was taken (NFR-18).
  /// Returns null when [bytes] are not a photo.
  static Uint8List? prepareJpeg(Uint8List bytes) {
    try {
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return null;
      var photo = img.bakeOrientation(decoded);
      if (photo.width > maxSide || photo.height > maxSide) {
        photo = photo.width >= photo.height
            ? img.copyResize(photo, width: maxSide)
            : img.copyResize(photo, height: maxSide);
      }
      photo.exif = img.ExifData();
      return img.encodeJpg(photo, quality: 82);
    } catch (_) {
      return null;
    }
  }
}
