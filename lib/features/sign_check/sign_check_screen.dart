import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/media/photo_service.dart';
import '../../core/theme/app_colors.dart';
import 'permit_field.dart';
import 'sign_check_result.dart';
import 'sign_check_service.dart';
import 'sign_result_screen.dart';

/// S-10 · "אפשר לחנות פה?": photo and confirmation (FR-27, FR-28, FR-33).
///
/// Nothing is sent before the driver presses "בדוק את השלט". The photos and
/// the permit answer live only in this screen: they are not saved on the
/// phone or on the server. A check never changes the map or the reports
/// (FR-34), so this screen returns nothing to the map.
class SignCheckScreen extends StatefulWidget {
  SignCheckScreen({
    super.key,
    SignCheckService? service,
    PhotoService? photoService,
    this.onOpenAppSettings,
  }) : service = service ?? SignCheckService(),
       photoService = photoService ?? PhotoService();

  final SignCheckService service;
  final PhotoService photoService;

  /// Opens the app's page in the device settings (camera permission).
  final VoidCallback? onOpenAppSettings;

  @override
  State<SignCheckScreen> createState() => _SignCheckScreenState();
}

class _SignCheckScreenState extends State<SignCheckScreen> {
  final _zoneController = TextEditingController();
  final List<Uint8List> _photos = [];
  PermitChoice _permitChoice = PermitChoice.notSpecified;

  bool _checking = false;
  bool _picking = false;
  String? _error;
  PhotoProblem? _photoProblem;

  bool get _busy => _checking || _picking;

  bool get _canCheck =>
      _photos.isNotEmpty &&
      !_busy &&
      (_permitChoice != PermitChoice.hasPermit ||
          _zoneController.text.trim().isNotEmpty);

  PermitAnswer get _permit => switch (_permitChoice) {
    PermitChoice.notSpecified => const PermitAnswer.notSpecified(),
    PermitChoice.noPermit => const PermitAnswer.none(),
    PermitChoice.hasPermit => PermitAnswer.zone(_zoneController.text.trim()),
  };

  @override
  void initState() {
    super.initState();
    // The check button depends on the zone text.
    _zoneController.addListener(_onZoneChanged);
  }

  void _onZoneChanged() => setState(() {});

  @override
  void dispose() {
    _zoneController.dispose();
    super.dispose();
  }

  /// Adds a photo. With [replaceLast] ("צלם מחדש") the new photo takes the
  /// place of the last one, which is never sent.
  Future<void> _pick(PhotoSource source, {bool replaceLast = false}) async {
    if (_busy) return;
    setState(() {
      _picking = true;
      _error = null;
      _photoProblem = null;
    });
    Uint8List? photo;
    PhotoProblem? problem;
    try {
      photo = await widget.photoService.pick(source);
    } on PhotoException catch (error) {
      problem = error.problem;
    }
    if (!mounted) return;
    setState(() {
      _picking = false;
      _photoProblem = problem;
      if (photo == null) return; // went back: the photos stay as they were
      if (replaceLast && _photos.isNotEmpty) _photos.removeLast();
      _photos.add(photo);
    });
  }

  Future<void> _check() async {
    // A quick double tap sends one request.
    if (!_canCheck) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _checking = true;
      _error = null;
    });
    SignCheckResult result;
    try {
      result = await widget.service.check(List.of(_photos), _permit);
    } on SignCheckException catch (error) {
      if (!mounted) return;
      // The photos stay, so "נסה שוב" does not need a new photo.
      setState(() {
        _checking = false;
        _error = error.message;
      });
      return;
    }
    if (!mounted) return;
    setState(() => _checking = false);
    await _showResult(result);
  }

  Future<void> _showResult(SignCheckResult result) async {
    final next = await Navigator.of(context).push<SignResultNext>(
      MaterialPageRoute(
        builder: (_) =>
            SignResultScreen(result: result, service: widget.service),
      ),
    );
    if (!mounted) return;
    switch (next) {
      case SignResultNext.addPhoto:
        // The photo is judged together with the earlier ones (FR-32).
        await _pick(PhotoSource.camera);
      case SignResultNext.newCheck:
        setState(() {
          _photos.clear();
          _error = null;
        });
      case SignResultNext.backToMap:
        Navigator.of(context).pop();
      case null:
        break; // the back button: stay here with the same photos
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('אפשר לחנות פה?')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_photos.isEmpty) const _Intro() else _buildPhotos(),
              const SizedBox(height: 16),
              ..._buildPhotoButtons(),
              if (_photoProblem != null) ...[
                const SizedBox(height: 12),
                _buildPhotoProblem(_photoProblem!),
              ],
              const SizedBox(height: 24),
              PermitField(
                choice: _permitChoice,
                zoneController: _zoneController,
                enabled: !_busy,
                onChanged: (choice) => setState(() => _permitChoice = choice),
              ),
              const SizedBox(height: 24),
              if (_error != null) ...[
                _Notice(icon: Icons.cloud_off, text: _error!),
                const SizedBox(height: 12),
              ],
              FilledButton.icon(
                key: const Key('check-sign'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  backgroundColor: AppColors.oceanTeal,
                ),
                onPressed: _canCheck ? _check : null,
                icon: _checking
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      )
                    : const Icon(Icons.search),
                label: Text(
                  _checking
                      ? 'בודקים את השלט…'
                      : _error != null
                      ? 'נסה שוב'
                      : 'בדוק את השלט',
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'התמונה נשלחת לבדיקה רק אחרי לחיצה על הכפתור, '
                'בלי מיקום ובלי פרטים אישיים.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPhotos() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Image.memory(
            _photos.last,
            key: const Key('sign-photo'),
            height: 260,
            fit: BoxFit.contain,
            semanticLabel: 'תמונת השלט שצולמה',
          ),
        ),
        if (_photos.length > 1) ...[
          const SizedBox(height: 8),
          Text(
            '${_photos.length} תמונות ייבדקו יחד',
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
      ],
    );
  }

  List<Widget> _buildPhotoButtons() {
    final hasPhoto = _photos.isNotEmpty;
    final style = OutlinedButton.styleFrom(
      minimumSize: const Size.fromHeight(52),
      foregroundColor: AppColors.oceanDeep,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    );
    return [
      if (hasPhoto)
        OutlinedButton.icon(
          key: const Key('retake-photo'),
          style: style,
          onPressed: _busy
              ? null
              : () => _pick(PhotoSource.camera, replaceLast: true),
          icon: const Icon(Icons.refresh),
          label: const Text('צלם מחדש'),
        )
      else
        FilledButton.icon(
          key: const Key('take-photo'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: _busy ? null : () => _pick(PhotoSource.camera),
          icon: const Icon(Icons.photo_camera_outlined),
          label: const Text('צלם את השלט'),
        ),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        key: const Key('pick-photo'),
        style: style,
        onPressed: _busy
            ? null
            : () => _pick(PhotoSource.gallery, replaceLast: hasPhoto),
        icon: const Icon(Icons.photo_library_outlined),
        label: const Text('בחר מהגלריה'),
      ),
    ];
  }

  Widget _buildPhotoProblem(PhotoProblem problem) {
    if (problem == PhotoProblem.unavailable) {
      return const _Notice(
        icon: Icons.broken_image_outlined,
        text: 'לא הצלחנו לפתוח את התמונה. נסו שוב או בחרו תמונה אחרת.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Notice(
          icon: Icons.no_photography_outlined,
          text:
              'אין גישה למצלמה. אפשר לאשר גישה בהגדרות '
              'או לבחור תמונה מהגלריה.',
        ),
        if (widget.onOpenAppSettings != null)
          TextButton.icon(
            onPressed: widget.onOpenAppSettings,
            icon: const Icon(Icons.settings),
            label: const Text('פתח הגדרות'),
          ),
      ],
    );
  }
}

/// What to do, before there is a photo.
class _Intro extends StatelessWidget {
  const _Intro();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.oceanMint),
      ),
      child: const Column(
        children: [
          Icon(
            Icons.document_scanner_outlined,
            size: 56,
            color: AppColors.oceanTeal,
          ),
          SizedBox(height: 12),
          Text(
            'צלמו את שלט החניה',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          SizedBox(height: 6),
          Text(
            'נקרא את השלט ונסביר אם מותר לחנות עכשיו, עד מתי ואם צריך '
            'לשלם. צלמו מקרוב, כך שרואים את השלט כולו.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// A technical message. It looks different from a result card on purpose.
class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.error;
    return Semantics(
      liveRegion: true,
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: color, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
