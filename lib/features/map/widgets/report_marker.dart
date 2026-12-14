import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/parking_report.dart';

/// FR-7 · The map marker of one active report.
///
/// The parking type is shown twice: by the pin's COLOR and by a TEXT label
/// above it, so the type is clear also without seeing colors (NFR-9).
/// The pin's tip points at the report's exact location.
class ReportMarker extends StatelessWidget {
  const ReportMarker({
    super.key,
    required this.report,
    this.onTap,
    this.count = 1,
  });

  /// Size given to flutter_map's Marker for this widget.
  static const double width = 96;
  // Room for the label at up to 130% text size.
  static const double height = 68;

  final ParkingReport report;

  /// How many reports share this exact point. With more than one, the
  /// marker shows the number instead of the type, and tapping it lets the
  /// driver choose a report (otherwise the markers would hide each other).
  final int count;

  /// Opening the report details is added in feature 3 (FR-13).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final type = report.paymentType;
    final isGroup = count > 1;
    final color = isGroup ? AppColors.oceanDeep : type.color;
    final label = isGroup ? '$count חניות' : type.label;

    return Semantics(
      button: onTap != null,
      label: isGroup
          ? '$count חניות פנויות באותה נקודה'
          : 'חניה פנויה, ${type.label}',
      excludeSemantics: true,
      // The marker is a fixed-size map graphic, so its label grows at most
      // 30% with the phone's text size. The same type is shown in full
      // size in the list and the details, and read by screen readers.
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: GestureDetector(
          onTap: onTap,
          // Bottom-aligned: the pin tip always touches the report's point,
          // whatever the label's height.
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Text label of the parking type.
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: color, width: 1.5),
                  ),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: color,
                      height: 1.3,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                // Round pin head with "P" (or the number of reports), colored by type.
                Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x40000000),
                        blurRadius: 6,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Text(
                    isGroup ? '$count' : 'P',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                ),
                // Small tip that points at the exact location.
                CustomPaint(
                  size: const Size(12, 8),
                  painter: _PinTipPainter(color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Draws a small downward triangle under the pin head.
class _PinTipPainter extends CustomPainter {
  _PinTipPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_PinTipPainter oldDelegate) => oldDelegate.color != color;
}
