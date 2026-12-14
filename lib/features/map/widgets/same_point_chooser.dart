import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/time_text.dart';
import '../../../models/parking_report.dart';

/// Several reports at the same point (for example, two drivers who left
/// the same parking lot) are drawn as one marker with a number. Tapping it
/// opens this short list, so every report can still be opened by itself.
///
/// Returns the chosen report, or null when the driver closed the list.
Future<ParkingReport?> showSamePointChooser(
  BuildContext context,
  List<ParkingReport> reports, {
  DateTime? serverNow,
}) {
  return showModalBottomSheet<ParkingReport>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(0, 0, 0, 16),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Semantics(
                header: true,
                child: Text(
                  '${reports.length} חניות פנויות באותה נקודה',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.oceanDeep,
                  ),
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('בחרו חניה כדי לראות את הפרטים.'),
            ),
            for (final report in reports)
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: report.paymentType.color,
                  foregroundColor: Colors.white,
                  child: const Text(
                    'P',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                title: Text(
                  report.paymentType.label,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(TimeText.reportTimes(report, serverNow)),
                // Mirrored in Hebrew: points left, the "forward" direction.
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).pop(report),
              ),
          ],
        ),
      ),
    ),
  );
}
