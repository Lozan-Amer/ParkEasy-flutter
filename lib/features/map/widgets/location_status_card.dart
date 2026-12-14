import 'package:flutter/material.dart';

import '../location_service.dart';
import 'map_message_card.dart';

/// FR-5 / US-2 · Explains why there is no location and what to do.
///
/// Each [LocationIssue] gets a clear title, the explanation from the PRD,
/// and the action that can fix it. The app never shows a default place as
/// if it were the driver's location.
class LocationStatusCard extends StatelessWidget {
  const LocationStatusCard({
    super.key,
    required this.issue,
    required this.onRequestPermission,
    required this.onOpenAppSettings,
    required this.onOpenLocationSettings,
    required this.onRetry,
  });

  final LocationIssue issue;
  final VoidCallback onRequestPermission;
  final VoidCallback onOpenAppSettings;
  final VoidCallback onOpenLocationSettings;
  final VoidCallback onRetry;

  /// Main explanation, worded as in US-2 of the product PRD.
  static const String explanation =
      'כדי לראות חניות סביבך ולדווח אפשר/י גישה למיקום.';

  /// Why reporting is not possible right now (FR-5: reporting is blocked).
  static const String reportingNote =
      'דיווח על חניה פנויה יתאפשר רק אחרי שיתקבל מיקום.';

  @override
  Widget build(BuildContext context) {
    switch (issue) {
      case LocationIssue.serviceDisabled:
        return MapMessageCard(
          icon: Icons.location_disabled,
          title: 'שירותי המיקום כבויים',
          message:
              'כדי לראות חניות סביבך ולדווח הפעילו את שירותי המיקום '
              'במכשיר.\n$reportingNote',
          actions: [
            FilledButton.icon(
              onPressed: onOpenLocationSettings,
              icon: const Icon(Icons.settings),
              label: const Text('להגדרות המיקום'),
            ),
            OutlinedButton(onPressed: onRetry, child: const Text('נסה שוב')),
          ],
        );
      case LocationIssue.permissionDenied:
        return MapMessageCard(
          icon: Icons.location_off,
          title: 'אין גישה למיקום',
          message: '$explanation\n$reportingNote',
          actions: [
            FilledButton.icon(
              onPressed: onRequestPermission,
              icon: const Icon(Icons.my_location),
              label: const Text('אפשר גישה למיקום'),
            ),
            OutlinedButton(
              onPressed: onOpenAppSettings,
              child: const Text('להגדרות'),
            ),
          ],
        );
      case LocationIssue.permissionDeniedForever:
        return MapMessageCard(
          icon: Icons.location_off,
          title: 'אין גישה למיקום',
          message:
              '$explanation אפשר לשנות זאת בהגדרות האפליקציה.\n'
              '$reportingNote',
          actions: [
            FilledButton.icon(
              onPressed: onOpenAppSettings,
              icon: const Icon(Icons.settings),
              label: const Text('להגדרות'),
            ),
          ],
        );
      case LocationIssue.timeout:
        return MapMessageCard(
          icon: Icons.gps_not_fixed,
          title: 'לא הצלחנו לקבל את המיקום שלך',
          message: '$explanation\nנסו שוב, רצוי במקום פתוח.\n$reportingNote',
          actions: [
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('נסה שוב'),
            ),
          ],
        );
    }
  }
}
