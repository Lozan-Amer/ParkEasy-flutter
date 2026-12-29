import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/media/photo_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../map/location_service.dart';
import '../my_car_service.dart';
import '../parked_car.dart';

/// The form that saves the current position as the car's place, with an
/// optional note and photo (FR-21).
class SaveCarForm extends StatefulWidget {
  const SaveCarForm({
    super.key,
    required this.service,
    required this.locationService,
    required this.photoService,
    required this.replacing,
    required this.onSaved,
    this.fallbackPosition,
    this.onCancel,
  });

  final MyCarService service;
  final LocationService locationService;
  final PhotoService photoService;
  final LatLng? fallbackPosition;

  /// True when a car is already saved and will be replaced.
  final bool replacing;
  final ValueChanged<ParkedCar> onSaved;
  final VoidCallback? onCancel;

  @override
  State<SaveCarForm> createState() => _SaveCarFormState();
}

class _SaveCarFormState extends State<SaveCarForm> {
  /// How long to wait for a fresh position.
  static const Duration _locationWait = Duration(seconds: 10);

  /// Above this the driver is told that the place is approximate.
  static const double _approximateMeters = 50;

  final _noteController = TextEditingController();
  bool _locating = true;
  LatLng? _position;
  double? _accuracy;
  Uint8List? _photo;
  bool _picking = false;
  bool _saving = false;
  String? _photoError;
  String? _saveError;

  bool get _busy => _picking || _saving;

  @override
  void initState() {
    super.initState();
    _locate();
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    LocationResult? result;
    try {
      result = await widget.locationService.getCurrentLocation().timeout(
        _locationWait,
      );
    } catch (_) {
      result = null; // also a timeout
    }
    if (!mounted) return;
    setState(() {
      _locating = false;
      _position = result?.position ?? widget.fallbackPosition;
      _accuracy = result?.accuracyMeters;
    });
  }

  Future<void> _pick(PhotoSource source) async {
    setState(() {
      _picking = true;
      _photoError = null;
    });
    Uint8List? photo;
    String? error;
    try {
      photo = await widget.photoService.pick(source);
    } on PhotoException catch (failure) {
      error = failure.problem == PhotoProblem.accessDenied
          ? 'אין גישה למצלמה. אפשר לבחור תמונה מהגלריה או לשמור בלי תמונה.'
          : 'לא הצלחנו לפתוח את התמונה. אפשר לנסות שוב או לשמור בלי תמונה.';
    }
    if (!mounted) return;
    setState(() {
      _picking = false;
      _photoError = error;
      _photo = photo ?? _photo; // went back: keep the earlier photo
    });
  }

  Future<void> _save() async {
    final position = _position;
    if (_busy || position == null) return; // a double tap saves once
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      final car = await widget.service.save(
        position: position,
        note: _noteController.text,
        photo: _photo,
      );
      if (mounted) widget.onSaved(car);
    } on MyCarException {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = 'המיקום לא נשמר. בדקו את החיבור לאינטרנט ונסו שוב.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = Theme.of(context).colorScheme.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildLocation(error),
        const SizedBox(height: 20),
        TextField(
          key: const Key('car-note'),
          controller: _noteController,
          enabled: !_saving,
          maxLength: MyCarService.maxNoteLength,
          decoration: const InputDecoration(
            labelText: 'הערה (לא חובה)',
            hintText: 'למשל: קומה 2-, ליד עמוד B12',
            prefixIcon: Icon(Icons.edit_note),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.all(Radius.circular(16)),
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (_photo != null) _buildPhoto(_photo!) else _buildPhotoButtons(),
        if (_photoError != null) ...[
          const SizedBox(height: 8),
          Text(_photoError!, style: TextStyle(color: error)),
        ],
        const SizedBox(height: 20),
        if (widget.replacing) ...[
          const Text(
            'השמירה תחליף את המיקום, ההערה והתמונה הקודמים.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
        ],
        if (_saveError != null) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              _saveError!,
              textAlign: TextAlign.center,
              style: TextStyle(color: error, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 12),
        ],
        FilledButton.icon(
          key: const Key('save-car'),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(56),
            backgroundColor: AppColors.oceanTeal,
          ),
          onPressed: _position == null || _locating || _busy ? null : _save,
          icon: _saving
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                )
              : const Icon(Icons.local_parking),
          label: Text(_saving ? 'שומר…' : 'שמרתי פה'),
        ),
        if (widget.onCancel != null)
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: _saving ? null : widget.onCancel,
            child: const Text('ביטול'),
          ),
      ],
    );
  }

  Widget _buildLocation(Color errorColor) {
    final IconData icon;
    final String title;
    final String message;
    var color = AppColors.oceanTeal;
    final accuracy = _accuracy;
    if (_locating) {
      icon = Icons.my_location;
      title = 'מאתרים את המיקום שלך…';
      message = 'הרכב יישמר במקום שבו את/ה נמצא/ת עכשיו.';
    } else if (_position == null) {
      icon = Icons.location_off_outlined;
      color = errorColor;
      title = 'אין מיקום';
      message = 'בלי מיקום אי אפשר לשמור איפה הרכב.';
    } else if (accuracy == null || accuracy > _approximateMeters) {
      icon = Icons.gps_not_fixed;
      color = AppColors.oceanMid;
      title = 'המיקום משוער';
      message = 'כדאי להוסיף הערה או תמונה, כדי למצוא את הרכב בקלות.';
    } else {
      icon = Icons.check_circle_outline;
      title = 'הרכב יישמר במיקום הנוכחי שלך';
      message = 'דיוק המיקום: כ־${accuracy.round()} מ׳.';
    }
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.5), width: 1.5),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(message),
                if (!_locating && _position == null)
                  Wrap(
                    children: [
                      TextButton(
                        onPressed: _locate,
                        child: const Text('נסה שוב'),
                      ),
                      TextButton(
                        onPressed: widget.locationService.openAppSettings,
                        child: const Text('פתח הגדרות'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPhoto(Uint8List photo) {
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.memory(
            photo,
            key: const Key('car-photo-preview'),
            height: 180,
            width: double.infinity,
            fit: BoxFit.cover,
            semanticLabel: 'תמונת מקום החניה',
          ),
        ),
        TextButton.icon(
          onPressed: _busy ? null : () => setState(() => _photo = null),
          icon: const Icon(Icons.close),
          label: const Text('הסר תמונה'),
        ),
      ],
    );
  }

  Widget _buildPhotoButtons() {
    final style = OutlinedButton.styleFrom(
      minimumSize: const Size(48, 48),
      foregroundColor: AppColors.oceanDeep,
    );
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        OutlinedButton.icon(
          key: const Key('car-take-photo'),
          style: style,
          onPressed: _busy ? null : () => _pick(PhotoSource.camera),
          icon: const Icon(Icons.photo_camera_outlined),
          label: const Text('צלם תמונה'),
        ),
        OutlinedButton.icon(
          key: const Key('car-pick-photo'),
          style: style,
          onPressed: _busy ? null : () => _pick(PhotoSource.gallery),
          icon: const Icon(Icons.photo_library_outlined),
          label: const Text('בחר מהגלריה'),
        ),
      ],
    );
  }
}
