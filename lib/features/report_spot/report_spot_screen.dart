import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../core/theme/app_colors.dart';
import '../../models/parking_report.dart';
import '../map/location_service.dart';
import 'report_spot_rules.dart';
import 'report_spot_service.dart';
import 'report_spot_settings.dart';

/// Opens S-4 from the map. Returns true when a report was saved, so the
/// map reloads and shows it.
Future<bool> openReportSpotScreen(
  BuildContext context, {
  required LocationService locationService,
  ReportSpotService? reportSpotService,
  LatLng? fallbackPosition,
}) async {
  final saved = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => ReportSpotScreen(
        locationService: locationService,
        reportSpotService: reportSpotService,
        fallbackPosition: fallbackPosition,
      ),
    ),
  );
  return saved ?? false;
}

enum _LocationState { locating, ready, unavailable }

/// S-4 · Report a free parking spot (FR-10, FR-11, FR-12, US-4).
///
/// The report is always saved at the driver's CURRENT position, which the
/// screen reads again when it opens. With the default choices a report
/// takes two taps: the button on the map and "פרסום הדיווח".
class ReportSpotScreen extends StatefulWidget {
  ReportSpotScreen({
    super.key,
    required this.locationService,
    ReportSpotService? reportSpotService,
    this.fallbackPosition,
  }) : reportSpotService = reportSpotService ?? ReportSpotService();

  final LocationService locationService;
  final ReportSpotService reportSpotService;

  /// The position the map already shows. Used when a fresh position does
  /// not arrive in time (for example in a browser on a computer); the
  /// driver then has to confirm it by hand.
  final LatLng? fallbackPosition;

  @override
  State<ReportSpotScreen> createState() => _ReportSpotScreenState();
}

class _ReportSpotScreenState extends State<ReportSpotScreen> {
  final _noteController = TextEditingController();

  _LocationState _locationState = _LocationState.locating;
  LocationResult? _location;

  int _departureMinutes = ReportSpotSettings.defaultDepartureMinutes;
  PaymentType _paymentType = PaymentType.free;

  bool _saving = false;
  String? _error;

  /// The driver ticked "I am next to the spot" for an inaccurate position.
  bool _locationConfirmed = false;

  bool get _accurate =>
      ReportSpotRules.isAccurateEnough(_location?.accuracyMeters);

  bool get _canSubmit =>
      _locationState == _LocationState.ready &&
      (_accurate || _locationConfirmed) &&
      !_saving;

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

  /// Reads the position again, so the report is placed where the driver
  /// is now and its accuracy is known (FR-12).
  Future<void> _locate() async {
    setState(() {
      _locationState = _LocationState.locating;
      _locationConfirmed = false;
      _error = null;
    });
    LocationResult? result;
    try {
      result = await widget.locationService
          .getCurrentLocation(askPermission: false)
          .timeout(ReportSpotSettings.locationWait);
    } catch (_) {
      // Also a timeout: the browser did not answer in time.
      result = null;
    }
    final fallback = widget.fallbackPosition;
    if ((result == null || !result.hasPosition) && fallback != null) {
      // Accuracy unknown, so the driver must confirm the place (FR-12).
      result = LocationResult.success(fallback, null);
    }
    if (!mounted) return;
    setState(() {
      _location = result;
      _locationState = (result != null && result.hasPosition)
          ? _LocationState.ready
          : _LocationState.unavailable;
    });
  }

  Future<void> _submit() async {
    final location = _location;
    if (!_canSubmit || location == null || location.position == null) return;

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.reportSpotService.createReport(
        position: location.position!,
        accuracyMeters: location.accuracyMeters,
        locationConfirmedByUser: _locationConfirmed,
        departureMinutes: _departureMinutes,
        paymentType: _paymentType,
        note: _noteController.text,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'הדיווח פורסם. תודה! '
            '+${ReportSpotSettings.pointsPerReport} נקודות',
          ),
        ),
      );
      Navigator.of(context).pop(true);
    } on ReportSpotException catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = _messageFor(error.problem);
      });
    }
  }

  /// "דקה", "5 דקות" or "שעה", so the sentence reads well in Hebrew.
  static String _durationText(int minutes) {
    if (minutes == 1) return 'דקה';
    if (minutes == 60) return 'שעה';
    return '$minutes דקות';
  }

  static String _messageFor(ReportSpotProblem problem) {
    switch (problem) {
      case ReportSpotProblem.lowAccuracy:
        return 'המיקום לא מדויק מספיק כדי לדווח. '
            'נסו שוב במקום פתוח.';
      case ReportSpotProblem.duplicateNearby:
        return 'כבר יש לך דיווח פעיל קרוב למקום הזה. '
            'אפשר לבטל אותו ולדווח מחדש.';
      case ReportSpotProblem.notLoggedIn:
        return 'צריך להיכנס לחשבון כדי לדווח.';
      case ReportSpotProblem.network:
        return 'הדיווח לא נשמר. בדקו את החיבור לאינטרנט ונסו שוב.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('דיווח על חניה פנויה')),
      body: SafeArea(
        // Not a lazy list: the whole form is built at once, so the
        // submit button exists even when it is below the visible area.
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _LocationCard(
                state: _locationState,
                accuracyMeters: _location?.accuracyMeters,
                accurate: _accurate,
                onRetry: _saving ? null : _locate,
              ),
              if (_locationState == _LocationState.ready && !_accurate)
                CheckboxListTile(
                  key: const Key('report-confirm-location'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  activeColor: AppColors.oceanTeal,
                  value: _locationConfirmed,
                  onChanged: _saving
                      ? null
                      : (value) =>
                            setState(() => _locationConfirmed = value ?? false),
                  title: const Text('אני נמצא/ת ליד החניה'),
                  subtitle: const Text(
                    'לדווח במיקום שמוצג במפה, גם אם הוא לא מדויק.',
                  ),
                ),
              const SizedBox(height: 24),
              const _SectionTitle(
                icon: Icons.schedule,
                text: 'תוך כמה זמן החניה תתפנה?',
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final minutes in ReportSpotSettings.departureOptions)
                    ChoiceChip(
                      key: Key('departure-$minutes'),
                      label: Text(minutes == 60 ? 'שעה' : '$minutes דק׳'),
                      selected: _departureMinutes == minutes,
                      selectedColor: AppColors.oceanTeal,
                      checkmarkColor: Colors.white,
                      labelStyle: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: _departureMinutes == minutes
                            ? Colors.white
                            : AppColors.oceanDeep,
                      ),
                      onSelected: _saving
                          ? null
                          : (_) => setState(() => _departureMinutes = minutes),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              const _SectionTitle(icon: Icons.local_parking, text: 'סוג החניה'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final type in PaymentType.values)
                    ChoiceChip(
                      key: Key('type-${type.dbValue}'),
                      label: Text(type.label),
                      selected: _paymentType == type,
                      selectedColor: AppColors.oceanTeal,
                      checkmarkColor: Colors.white,
                      labelStyle: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: _paymentType == type
                            ? Colors.white
                            : AppColors.oceanDeep,
                      ),
                      onSelected: _saving
                          ? null
                          : (_) => setState(() => _paymentType = type),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              TextField(
                key: const Key('report-note'),
                controller: _noteController,
                enabled: !_saving,
                maxLength: ReportSpotSettings.maxNoteLength,
                decoration: const InputDecoration(
                  labelText: 'הערה (לא חובה)',
                  hintText: 'למשל: ליד הכניסה לבניין',
                  prefixIcon: Icon(Icons.edit_note),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(16)),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.oceanMint.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline, color: AppColors.oceanTeal),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'הדיווח יוצג לנהגים ${_durationText(_departureMinutes)} ועוד '
                        '${ReportSpotSettings.graceMinutes} דקות, ואז ייעלם לבד.',
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: theme.colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              FilledButton.icon(
                key: const Key('report-submit'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  backgroundColor: AppColors.oceanTeal,
                  textStyle: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onPressed: _canSubmit ? _submit : null,
                icon: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      )
                    : const Icon(Icons.campaign_outlined),
                label: Text(_saving ? 'שומר…' : 'פרסום הדיווח'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows where the report will be placed and whether the position is
/// accurate enough (FR-12).
class _LocationCard extends StatelessWidget {
  const _LocationCard({
    required this.state,
    required this.accuracyMeters,
    required this.accurate,
    required this.onRetry,
  });

  final _LocationState state;
  final double? accuracyMeters;
  final bool accurate;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final IconData icon;
    final Color color;
    final String title;
    final String message;
    var showRetry = false;

    switch (state) {
      case _LocationState.locating:
        icon = Icons.my_location;
        color = AppColors.oceanTeal;
        title = 'מאתרים את המיקום שלך…';
        message = 'הדיווח יישמר במקום שבו את/ה נמצא/ת עכשיו.';
      case _LocationState.unavailable:
        icon = Icons.location_off_outlined;
        color = Theme.of(context).colorScheme.error;
        title = 'אין מיקום';
        message = 'בלי מיקום אי אפשר לדווח על חניה.';
        showRetry = true;
      case _LocationState.ready:
        final meters = accuracyMeters?.round();
        if (accurate) {
          icon = Icons.check_circle_outline;
          color = AppColors.success;
          title = 'הדיווח יישמר במיקום הנוכחי שלך';
          message = 'דיוק המיקום: כ־$meters מ׳.';
        } else {
          icon = Icons.gps_not_fixed;
          color = Theme.of(context).colorScheme.error;
          title = 'המיקום לא מדויק מספיק';
          message = meters == null
              ? 'דיוק המיקום לא ידוע. נדרש דיוק של '
                    '${ReportSpotSettings.maxAccuracyMeters.round()} מ׳ לפחות.'
              : 'דיוק המיקום כ־$meters מ׳. נדרש דיוק של '
                    '${ReportSpotSettings.maxAccuracyMeters.round()} מ׳ לפחות.';
          showRetry = true;
        }
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.45), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.12),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            if (state == _LocationState.locating)
              const SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 3),
              )
            else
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
                  // Under the text, so it fits a narrow screen with
                  // large text (NFR-9).
                  if (showRetry)
                    TextButton.icon(
                      key: const Key('report-retry-location'),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh),
                      label: const Text('נסה שוב'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A section heading with a small icon.
class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 22, color: AppColors.oceanTeal),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.oceanDeep,
            ),
          ),
        ),
      ],
    );
  }
}
