import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../models/parking_report.dart';
import 'report_actions_service.dart';

/// The "נתפסה" and "בטל דיווח" buttons in S-5, under "נווט"
/// (FR-15, FR-26, US-7).
///
///  * "נתפסה" is shown to every driver.
///  * "בטל דיווח" is shown only to the driver who created the report.
///
/// When the report stopped being active (by this action, or because
/// someone else was faster), [onReportInactive] is called and the details
/// sheet closes, so the map reloads and the report disappears.
class ReportActionsBar extends StatefulWidget {
  ReportActionsBar({
    super.key,
    required this.report,
    required this.onReportInactive,
    ReportActionsService? service,
  }) : service = service ?? ReportActionsService();

  final ParkingReport report;
  final VoidCallback onReportInactive;
  final ReportActionsService service;

  @override
  State<ReportActionsBar> createState() => _ReportActionsBarState();
}

class _ReportActionsBarState extends State<ReportActionsBar> {
  bool _busy = false;
  String? _error;

  Future<void> _run(
    Future<ReportActionOutcome> Function() action, {
    required String doneMessage,
  }) async {
    // The buttons are disabled while busy, so a double tap sends once.
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final outcome = await action();
      if (!mounted) return;
      switch (outcome) {
        case ReportActionOutcome.done:
          messenger?.showSnackBar(SnackBar(content: Text(doneMessage)));
          widget.onReportInactive();
        case ReportActionOutcome.alreadyInactive:
          messenger?.showSnackBar(
            const SnackBar(content: Text('הדיווח כבר אינו פעיל.')),
          );
          widget.onReportInactive();
        case ReportActionOutcome.notAllowed:
          setState(() {
            _busy = false;
            _error = 'השרת לא אישר את הפעולה. נסו שוב מאוחר יותר.';
          });
      }
    } on ReportActionException {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'הפעולה לא נשמרה. בדקו את החיבור לאינטרנט ונסו שוב.';
      });
    }
  }

  Future<void> _confirmCancel() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('לבטל את הדיווח?'),
        content: const Text('הדיווח יוסר מהמפה ומהרשימה של כל הנהגים.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('חזרה'),
          ),
          TextButton(
            key: const Key('confirm-cancel-report'),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('בטל דיווח'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(
      () => widget.service.cancelMyReport(widget.report),
      doneMessage: 'הדיווח בוטל.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isMine = widget.service.canCancel(widget.report);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        FilledButton.icon(
          key: const Key('mark-taken'),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            backgroundColor: AppColors.oceanTeal,
            foregroundColor: Colors.white,
            textStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          onPressed: _busy
              ? null
              : () => _run(
                  () => widget.service.markTaken(widget.report),
                  doneMessage: 'סומן שהחניה נתפסה. תודה!',
                ),
          icon: const Icon(Icons.check_circle_outline),
          label: const Text('נתפסה'),
        ),
        if (isMine) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            key: const Key('cancel-report'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              foregroundColor: theme.colorScheme.error,
              side: BorderSide(
                color: theme.colorScheme.error.withValues(alpha: 0.6),
                width: 1.5,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            onPressed: _busy ? null : _confirmCancel,
            icon: const Icon(Icons.cancel_outlined),
            label: const Text('בטל דיווח'),
          ),
        ],
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: theme.colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
