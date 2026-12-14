import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/geo_utils.dart';
import '../../core/utils/time_text.dart';
import '../../models/parking_report.dart';

/// One row of the list: a report and its distance from the reference point.
class ListedReport {
  const ListedReport({required this.report, required this.distanceMeters});

  final ParkingReport report;
  final double distanceMeters;

  /// Active reports, nearest first, measured from [reference] NOW (FR-8).
  /// Pure and static, so the order is unit-tested.
  static List<ListedReport> sortByDistance(
    List<ParkingReport> reports,
    LatLng reference,
  ) {
    final listed = [
      for (final report in reports)
        ListedReport(
          report: report,
          distanceMeters: GeoUtils.distanceInMeters(
            reference,
            LatLng(report.latitude, report.longitude),
          ),
        ),
    ];
    listed.sort((a, b) => a.distanceMeters.compareTo(b.distanceMeters));
    return listed;
  }
}

/// FR-8 · The list of active reports under the map (screen S-2).
///
/// Collapsed it shows the nearest reports; "הצג הכל" makes it taller.
/// Every row has its own "נווט" button, so navigating from the list takes
/// two taps: "נווט" and the app (NFR-12, US-6).
class NearbyListPanel extends StatefulWidget {
  const NearbyListPanel({
    super.key,
    required this.reports,
    required this.aroundDestination,
    required this.onOpenDetails,
    required this.onNavigate,
    this.serverNow,
  });

  final List<ListedReport> reports;

  /// The server's current time, for "דווח לפני…" (null when unknown).
  final DateTime? serverNow;

  /// Distances are "מהיעד" (true) or "ממך" (false).
  final bool aroundDestination;

  final void Function(ParkingReport report) onOpenDetails;
  final void Function(ParkingReport report) onNavigate;

  static const Key toggleKey = ValueKey('nearby-list-toggle');

  @override
  State<NearbyListPanel> createState() => _NearbyListPanelState();
}

class _NearbyListPanelState extends State<NearbyListPanel> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final reports = widget.reports;
    final screenHeight = MediaQuery.sizeOf(context).height;
    // Collapsed: about two rows. Expanded: up to half of the screen.
    // The whole panel scrolls inside this height, so even a small phone
    // with very large text keeps the map visible (NFR-9).
    final maxHeight = screenHeight * (_expanded ? 0.55 : 0.3);
    // The count is already in the counter above the map; the list title
    // says what the order is.
    final title = widget.aroundDestination
        ? 'החניות ליד היעד, מהקרובה ביותר'
        : 'החניות הקרובות אליך, מהקרובה ביותר';

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 4, 0),
      child: Row(
        children: [
          const Icon(Icons.format_list_bulleted, color: AppColors.oceanTeal),
          const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: AppColors.oceanDeep,
                ),
              ),
            ),
          ),
          if (reports.length > 2)
            IconButton(
              key: NearbyListPanel.toggleKey,
              tooltip: _expanded ? 'הקטן את הרשימה' : 'הצג את כל הרשימה',
              onPressed: () => setState(() => _expanded = !_expanded),
              icon: Icon(_expanded ? Icons.expand_more : Icons.expand_less),
            ),
        ],
      ),
    );

    return Material(
      color: Colors.white,
      elevation: 12,
      shadowColor: const Color(0x66000000),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: ListView.separated(
          shrinkWrap: true,
          padding: const EdgeInsets.only(top: 4, bottom: 8),
          itemCount: reports.length + 1,
          separatorBuilder: (_, index) => index == 0
              ? const SizedBox.shrink()
              : const Divider(height: 1, indent: 16, endIndent: 16),
          itemBuilder: (context, index) => index == 0
              ? header
              : _ReportRow(
                  listed: reports[index - 1],
                  aroundDestination: widget.aroundDestination,
                  serverNow: widget.serverNow,
                  onOpenDetails: widget.onOpenDetails,
                  onNavigate: widget.onNavigate,
                ),
        ),
      ),
    );
  }
}

class _ReportRow extends StatelessWidget {
  const _ReportRow({
    required this.listed,
    required this.aroundDestination,
    required this.serverNow,
    required this.onOpenDetails,
    required this.onNavigate,
  });

  final ListedReport listed;
  final bool aroundDestination;
  final DateTime? serverNow;
  final void Function(ParkingReport report) onOpenDetails;
  final void Function(ParkingReport report) onNavigate;

  @override
  Widget build(BuildContext context) {
    final report = listed.report;
    final type = report.paymentType;
    final distance =
        '${GeoUtils.formatDistance(listed.distanceMeters)} '
        '${aroundDestination ? 'מהיעד' : 'ממך'}';
    final times = TimeText.reportTimes(report, serverNow);

    return InkWell(
      onTap: () => onOpenDetails(report),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
        child: Row(
          children: [
            // Type: color AND text (NFR-9).
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: type.color,
                shape: BoxShape.circle,
              ),
              child: const Text(
                'P',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Semantics(
                button: true,
                label: '${type.label}, $distance. $times. הקישו לפרטים',
                excludeSemantics: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${type.label} · $distance',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.oceanDeep,
                      ),
                    ),
                    Text(times, style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: () => onNavigate(report),
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 44)),
              icon: const Icon(Icons.navigation, size: 18),
              label: Text(
                'נווט',
                semanticsLabel: 'נווט ל${type.label}, $distance',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
