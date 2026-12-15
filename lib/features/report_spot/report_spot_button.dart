import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// The "דווח על חניה פנויה" button on the map (FR-10).
///
/// It is disabled while the driver's location is unknown, because a
/// report is always saved at the current position (FR-5, FR-12).
class ReportSpotButton extends StatelessWidget {
  const ReportSpotButton({
    super.key,
    required this.enabled,
    required this.onPressed,
  });

  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: enabled ? 'דווח על חניה פנויה' : 'צריך מיקום כדי לדווח על חניה',
      child: FilledButton.icon(
        key: const Key('report-spot-button'),
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.oceanTeal,
          foregroundColor: Colors.white,
          disabledBackgroundColor: Colors.grey.shade400,
          disabledForegroundColor: Colors.white,
          minimumSize: const Size(48, 56),
          elevation: 4,
          padding: const EdgeInsets.symmetric(horizontal: 18),
        ),
        onPressed: enabled ? onPressed : null,
        icon: const Icon(Icons.add_location_alt_outlined),
        label: const Text(
          'דווח על חניה פנויה',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}
