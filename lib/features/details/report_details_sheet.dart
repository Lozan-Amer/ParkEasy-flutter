import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../core/theme/app_colors.dart';
import '../../core/time/server_clock.dart';
import '../../core/utils/geo_utils.dart';
import '../../core/utils/time_text.dart';
import '../map/map_settings.dart';
import '../map/widgets/map_message_card.dart';
import '../navigation/navigation_chooser.dart';
import '../navigation/navigation_service.dart';
import '../report_actions/report_actions_bar.dart';
import 'report_details_service.dart';

/// Opens S-5 for [reportId] as a sheet over the map.
/// Returns true when the report turned out to be no longer active, so the
/// map can reload and remove it.
Future<bool> showReportDetails(
  BuildContext context, {
  required String reportId,
  required ReportDetailsService detailsService,
  required NavigationService navigationService,
  ServerClock? serverClock,
  LatLng? referencePoint,
  bool referenceIsDestination = false,
}) async {
  final becameInactive = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => ReportDetailsSheet(
      reportId: reportId,
      detailsService: detailsService,
      navigationService: navigationService,
      serverClock: serverClock,
      referencePoint: referencePoint,
      referenceIsDestination: referenceIsDestination,
    ),
  );
  return becameInactive ?? false;
}

enum _DetailsPhase { loading, loaded, inactive, failed }

/// S-5 · Report details (FR-13, US-5) and the "נווט" button (FR-14).
///
/// The details are read FRESH from the server when the sheet opens, and
/// re-checked every 30 seconds, so a report that was taken, cancelled or
/// expired meanwhile shows "הדיווח כבר אינו פעיל" and cannot be navigated to.
class ReportDetailsSheet extends StatefulWidget {
  ReportDetailsSheet({
    super.key,
    required this.reportId,
    required this.detailsService,
    required this.navigationService,
    ServerClock? serverClock,
    this.referencePoint,
    this.referenceIsDestination = false,
  }) : serverClock = serverClock ?? ServerClock.instance;

  final String reportId;
  final ReportDetailsService detailsService;
  final NavigationService navigationService;

  /// The server's time, for expiry and "דווח לפני…" (NFR-11).
  final ServerClock serverClock;
  final LatLng? referencePoint;
  final bool referenceIsDestination;

  @override
  State<ReportDetailsSheet> createState() => _ReportDetailsSheetState();
}

class _ReportDetailsSheetState extends State<ReportDetailsSheet> {
  _DetailsPhase _phase = _DetailsPhase.loading;
  ReportDetails? _details;
  Timer? _recheckTimer;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _load();
    _recheckTimer = Timer.periodic(
      MapSettings.expiryRecheckInterval,
      (_) => _recheck(),
    );
  }

  @override
  void dispose() {
    _recheckTimer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _phase = _DetailsPhase.loading);
    try {
      final details = await widget.detailsService.fetch(widget.reportId);
      if (!mounted) return;
      setState(() {
        _details = details;
        _phase = details.isActive
            ? _DetailsPhase.loaded
            : _DetailsPhase.inactive;
      });
    } on ReportDetailsException {
      if (!mounted) return;
      setState(() => _phase = _DetailsPhase.failed);
    }
  }

  /// Every 30 s: expired by time, or changed on the server?
  Future<void> _recheck() async {
    if (_phase != _DetailsPhase.loaded || _checking) return;
    final report = _details!.report!;
    // Expired by the SERVER's time: no request needed. With no server time
    // yet, the server is asked below and decides with its own clock.
    if (!report.isActive(now: widget.serverClock.now())) {
      setState(() => _phase = _DetailsPhase.inactive);
      return;
    }
    _checking = true;
    try {
      final active = await widget.detailsService.isStillActive(report.id);
      if (mounted && !active) {
        setState(() => _phase = _DetailsPhase.inactive);
      } else if (mounted) {
        setState(() {}); // refresh "דווח לפני X דקות"
      }
    } catch (_) {
      // A failed background check keeps what is shown; the next one retries.
    } finally {
      _checking = false;
    }
  }

  void _close() => Navigator.of(context).pop(_phase == _DetailsPhase.inactive);

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Semantics(
          liveRegion: true,
          child: switch (_phase) {
            _DetailsPhase.loading => const _Centered(
              child: Column(
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text('טוען את פרטי הדיווח…'),
                ],
              ),
            ),
            _DetailsPhase.failed => MapMessageCard(
              icon: Icons.cloud_off,
              title: 'לא הצלחנו לטעון את פרטי הדיווח',
              message: 'בדקו את החיבור לאינטרנט ונסו שוב.',
              actions: [
                OutlinedButton(onPressed: _close, child: const Text('סגור')),
                FilledButton.icon(
                  onPressed: _load,
                  icon: const Icon(Icons.refresh),
                  label: const Text('טען שוב'),
                ),
              ],
            ),
            _DetailsPhase.inactive => _buildInactive(),
            _DetailsPhase.loaded => _buildDetails(_details!),
          },
        ),
      ),
    );
  }

  Widget _buildInactive() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const MapMessageCard(
          icon: Icons.block,
          title: 'הדיווח כבר אינו פעיל',
          message:
              'החניה נתפסה, הדיווח בוטל או שתוקפו פג. '
              'היא תוסר מהמפה ומהרשימה.',
        ),
        const SizedBox(height: 16),
        // Disabled, as required: no navigation to a spot that is gone.
        const FilledButton(onPressed: null, child: Text('נווט')),
        const SizedBox(height: 8),
        TextButton(onPressed: _close, child: const Text('סגור')),
      ],
    );
  }

  Widget _buildDetails(ReportDetails details) {
    final report = details.report!;
    final serverNow = widget.serverClock.now();
    final reporter = details.reporter!;
    final type = report.paymentType;
    final theme = Theme.of(context);
    final reference = widget.referencePoint;
    final distance = reference == null
        ? null
        : GeoUtils.formatDistance(
            GeoUtils.distanceInMeters(
              reference,
              LatLng(report.latitude, report.longitude),
            ),
          );
    final note = report.note?.trim() ?? '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: type.color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: type.color, width: 1.5),
              ),
              child: Text(
                type.label,
                style: TextStyle(
                  color: _darker(type.color),
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'חניה פנויה',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: AppColors.oceanDeep,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _InfoRow(
          icon: Icons.schedule,
          text: serverNow == null
              ? 'זמן הדיווח לא ידוע כרגע'
              : TimeText.reportedAgo(
                  report.minutesSinceReported(now: serverNow),
                ),
        ),
        _InfoRow(
          icon: Icons.directions_car_outlined,
          text: serverNow == null
              ? 'זמן פינוי צפוי ${TimeText.clock(report.expectedDepartureAt)}'
              : '${TimeText.departure(report.minutesUntilDeparture(now: serverNow))} '
                    '(זמן פינוי צפוי ${TimeText.clock(report.expectedDepartureAt)})',
        ),
        if (distance != null)
          _InfoRow(
            icon: Icons.place_outlined,
            text: widget.referenceIsDestination
                ? '$distance מהיעד'
                : '$distance ממך',
          ),
        _InfoRow(
          icon: Icons.notes,
          text: note.isEmpty ? 'אין הערה' : 'הערה: $note',
        ),
        _InfoRow(
          icon: Icons.emoji_events_outlined,
          text: reporter.score == null
              ? 'דווח על ידי ${reporter.displayName}'
              : 'דווח על ידי ${reporter.displayName} · ניקוד ${reporter.score}',
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: () => showNavigationChooser(
            context,
            service: widget.navigationService,
            latitude: report.latitude,
            longitude: report.longitude,
          ),
          icon: const Icon(Icons.navigation),
          label: const Text('נווט'),
        ),
        // Lozan, FR-15 / FR-26: the "נתפסה" and "בטל דיווח" buttons.
        // After an action the sheet closes with `true`, so the map
        // reloads and the report disappears. ("דיווח שגוי", FR-16, is
        // not in Sprint 01.)
        ReportActionsBar(
          report: report,
          onReportInactive: () => Navigator.of(context).pop(true),
        ),
      ],
    );
  }

  /// Darker shade of a type color, so its text passes contrast on white.
  static Color _darker(Color color) =>
      Color.lerp(color, Colors.black, 0.35) ?? color;
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: AppColors.oceanTeal),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodyLarge),
          ),
        ],
      ),
    );
  }
}

class _Centered extends StatelessWidget {
  const _Centered({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 32),
    child: Center(child: child),
  );
}
