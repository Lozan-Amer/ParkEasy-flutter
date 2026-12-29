import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import 'sign_check_result.dart';
import 'sign_check_service.dart';

/// What the driver wants after reading the result.
enum SignResultNext { addPhoto, newCheck, backToMap }

/// S-11 · The result card (FR-31, FR-32, FR-34).
///
/// Shows what the server decided and why, and what was read in the photo, so
/// the driver can notice a wrong reading. When only the permit answer is
/// missing, it asks for it here and judges again without a new photo.
class SignResultScreen extends StatefulWidget {
  const SignResultScreen({
    super.key,
    required this.result,
    required this.service,
  });

  final SignCheckResult result;
  final SignCheckService service;

  @override
  State<SignResultScreen> createState() => _SignResultScreenState();
}

class _SignResultScreenState extends State<SignResultScreen> {
  late SignCheckResult _result = widget.result;
  bool _busy = false;
  String? _error;

  Future<void> _answer(PermitAnswer permit) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.service.answerPermit(_result.scanId, permit);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _result = result;
      });
    } on SignCheckException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    }
  }

  void _close(SignResultNext next) => Navigator.of(context).pop(next);

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return Scaffold(
      appBar: AppBar(title: const Text('תוצאת הבדיקה')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _StatusCard(result: result),
              const SizedBox(height: 16),
              ..._buildQuestion(result),
              if (result.status != SignStatus.uncertain ||
                  result.permitZone != null ||
                  result.paymentRequired != null)
                _DetailsCard(result: result),
              const SizedBox(height: 16),
              _EvidenceCard(evidence: result.evidence),
              const SizedBox(height: 16),
              const _Disclaimer(),
              const SizedBox(height: 20),
              OutlinedButton.icon(
                key: const Key('new-check'),
                style: _outlined,
                onPressed: _busy ? null : () => _close(SignResultNext.newCheck),
                icon: const Icon(Icons.document_scanner_outlined),
                label: const Text('בדיקה חדשה'),
              ),
              const SizedBox(height: 10),
              TextButton(
                key: const Key('back-to-map'),
                style: TextButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: _busy
                    ? null
                    : () => _close(SignResultNext.backToMap),
                child: const Text('חזרה למפה'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static final ButtonStyle _outlined = OutlinedButton.styleFrom(
    minimumSize: const Size.fromHeight(52),
    foregroundColor: AppColors.oceanDeep,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
  );

  /// One focused request, only when it can help (FR-32).
  List<Widget> _buildQuestion(SignCheckResult result) {
    final List<Widget> buttons;
    switch (result.missingAction) {
      case MissingAction.none:
        return const [];
      case MissingAction.retake:
      case MissingAction.addPhoto:
        buttons = [
          FilledButton.icon(
            key: const Key('add-photo'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: () => _close(SignResultNext.addPhoto),
            icon: const Icon(Icons.photo_camera_outlined),
            label: Text(
              result.missingAction == MissingAction.retake
                  ? 'צלם שוב'
                  : 'צלם תמונה נוספת',
            ),
          ),
        ];
      case MissingAction.answerPermit:
        final zone = result.permitZone ?? '';
        final answers = <(Key, String, PermitAnswer)>[
          (
            const Key('answer-same-zone'),
            'כן, לאזור $zone',
            PermitAnswer.zone(zone),
          ),
          // Another zone and no permit get the same answer from the server,
          // so there is no need to ask which other zone.
          (
            const Key('answer-other-zone'),
            'יש לי תו לאזור אחר',
            const PermitAnswer.none(),
          ),
          (
            const Key('answer-no-permit'),
            'אין לי תו של הרשות הזו',
            const PermitAnswer.none(),
          ),
        ];
        buttons = [
          for (final (key, label, answer) in answers)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: OutlinedButton(
                key: key,
                style: _outlined,
                onPressed: _busy ? null : () => _answer(answer),
                child: Text(label),
              ),
            ),
          if (_busy) const LinearProgressIndicator(),
        ];
    }
    return [
      ...buttons,
      if (_error != null)
        Semantics(
          liveRegion: true,
          child: Text(
            _error!,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.error,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      const SizedBox(height: 16),
    ];
  }
}

/// The decision: symbol, fixed wording and reason.
class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.result});

  final SignCheckResult result;

  @override
  Widget build(BuildContext context) {
    // Dark enough for text on white (contrast above 4.5:1).
    final color = switch (result.status) {
      SignStatus.allowed => const Color(0xFF15803D),
      SignStatus.prohibited => const Color(0xFFB91C1C),
      SignStatus.uncertain => const Color(0xFFB45309),
    };
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Color.alphaBlend(color.withValues(alpha: 0.08), Colors.white),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: color, width: 2),
        ),
        child: Column(
          children: [
            ExcludeSemantics(
              child: CircleAvatar(
                radius: 32,
                backgroundColor: color,
                child: Text(
                  result.status.symbol,
                  style: const TextStyle(fontSize: 32, color: Colors.white),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              result.status.title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              result.explanation,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 10),
            Text(
              'נבדק לפי השעה עכשיו: ${result.checkedAt}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

/// Until when, payment and permit. What the sign does not say is shown as
/// unknown, never as "no limit" or "no payment" (FR-31).
class _DetailsCard extends StatelessWidget {
  const _DetailsCard({required this.result});

  final SignCheckResult result;

  static const String unknown = 'לא ידוע מהשלט';

  @override
  Widget build(BuildContext context) {
    final zone = result.permitZone;
    return _Card(
      children: [
        if (result.status == SignStatus.allowed)
          _DetailRow(
            icon: Icons.schedule,
            label: 'עד מתי',
            value: result.allowedUntil ?? unknown,
          ),
        _DetailRow(
          icon: Icons.payments_outlined,
          label: 'תשלום',
          value: switch (result.paymentRequired) {
            true => 'נדרש',
            false => 'לא נדרש לפי השלט',
            null => unknown,
          },
        ),
        _DetailRow(
          icon: Icons.badge_outlined,
          label: 'תו נדרש',
          value: zone == null ? 'לא זוהה בשלט' : 'אזור $zone',
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Icon(icon, size: 22, color: AppColors.oceanTeal),
            const SizedBox(width: 10),
            Text('$label: '),
            Expanded(
              child: Text(
                value,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EvidenceCard extends StatelessWidget {
  const _EvidenceCard({required this.evidence});

  final List<SignEvidence> evidence;

  @override
  Widget build(BuildContext context) {
    return _Card(
      children: [
        const Text(
          'מה נקלט בתמונה',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        if (evidence.isEmpty) const Text('לא נקלט שום דבר קריא.'),
        for (final item in evidence)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('• '),
                Expanded(child: Text(item.label)),
              ],
            ),
          ),
      ],
    );
  }
}

class _Disclaimer extends StatelessWidget {
  const _Disclaimer();

  @override
  Widget build(BuildContext context) {
    return Text(
      'ההערכה מבוססת רק על מה שנקלט בתמונה ולא מחליפה את קריאת השילוט '
      'במקום. הבדיקה לא אומרת אם המקום פנוי.',
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.bodySmall,
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFDCE6EC)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}
