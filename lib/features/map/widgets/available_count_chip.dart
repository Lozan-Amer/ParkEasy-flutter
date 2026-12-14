import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// The "N חניות פנויות" counter at the top of the map (screen S-2).
class AvailableCountChip extends StatelessWidget {
  const AvailableCountChip({
    super.key,
    required this.count,
    required this.radiusText,
    this.loading = false,
    this.aroundDestination = false,
  });

  final int count;

  /// The search radius as text, e.g. "2 ק״מ" (used when there are none).
  final String radiusText;

  /// True while the first load is running.
  final bool loading;

  /// True when the reports are counted around a chosen destination.
  final bool aroundDestination;

  /// Hebrew text for [count] parking spots. Static and pure so it can be
  /// unit-tested, and so the counter and the tests use the same wording.
  static String label(
    int count,
    String radiusText, {
    bool aroundDestination = false,
  }) {
    final where = aroundDestination ? ' ליד היעד' : '';
    if (count == 0) {
      return aroundDestination
          ? 'אין כרגע דיווחים פעילים ליד היעד'
          : 'אין כרגע חניות פנויות ברדיוס $radiusText';
    }
    if (count == 1) return 'חניה פנויה אחת$where';
    return '$count חניות פנויות$where';
  }

  @override
  Widget build(BuildContext context) {
    final text = loading
        ? 'טוען חניות…'
        : label(count, radiusText, aroundDestination: aroundDestination);

    return Semantics(
      liveRegion: true,
      label: text,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (loading)
              const SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: count > 0 ? AppColors.success : Colors.grey,
                  shape: BoxShape.circle,
                ),
              ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                text,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.oceanDeep,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
