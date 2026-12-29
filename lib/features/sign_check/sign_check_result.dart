/// The driver's answer about a zone permit (FR-28). The app never assumes
/// that the driver has a permit.
class PermitAnswer {
  const PermitAnswer.notSpecified() : kind = 'not_specified', zone = null;
  const PermitAnswer.none() : kind = 'none', zone = null;
  const PermitAnswer.zone(String this.zone) : kind = 'zone';

  final String kind;
  final String? zone;

  Map<String, dynamic> toJson() => {
    'kind': kind,
    if (zone != null) 'zone': zone,
  };
}

/// The three possible answers (FR-31), with the PRD's fixed wording. The
/// symbol is part of the answer, so it never depends on color (NFR-22).
enum SignStatus {
  allowed('✓', 'מותר לפי המידע שנקלט'),
  prohibited('✕', 'אסור לפי המידע שנקלט'),
  uncertain('⚠', 'אין מספיק מידע לקביעה');

  const SignStatus(this.symbol, this.title);

  final String symbol;
  final String title;
}

/// What the driver can do about missing information (FR-32).
enum MissingAction {
  retake,
  addPhoto,
  answerPermit,
  none;

  static MissingAction fromJson(Object? value) => switch (value) {
    'retake' => retake,
    'add_photo' => addPhoto,
    'answer_permit' => answerPermit,
    'none' => none,
    _ => throw const FormatException('unknown action'),
  };
}

/// One thing that the model saw in the photo.
class SignEvidence {
  const SignEvidence({required this.kind, this.text, this.colors = const []});

  /// `sign_text`, `arrow` or `curb_marking`.
  final String kind;
  final String? text;
  final List<String> colors;

  static const Map<String, String> _colorNames = {
    'red': 'אדום',
    'white': 'לבן',
    'blue': 'כחול',
    'yellow': 'צהוב',
    'black': 'שחור',
    'gray': 'אפור',
    'grey': 'אפור',
  };

  /// The line shown under "מה נקלט בתמונה".
  String get label {
    switch (kind) {
      case 'arrow':
        return 'חץ על השלט';
      case 'curb_marking':
        if (colors.isEmpty) return 'סימון על אבן השפה';
        final names = colors.map((c) => _colorNames[c.toLowerCase()] ?? c);
        return 'סימון על אבן השפה: ${names.join('־')}';
      default:
        return text ?? 'שלט שלא ניתן לקרוא';
    }
  }
}

/// The server's answer for one check (PRD section 11). The app only shows
/// it: it never calculates or changes the decision.
class SignCheckResult {
  const SignCheckResult({
    required this.scanId,
    required this.status,
    required this.checkedAt,
    required this.explanation,
    this.allowedUntil,
    this.paymentRequired,
    this.permitZone,
    this.evidence = const [],
    this.missingAction = MissingAction.none,
  });

  /// Identifies the evidence, to judge it again after a permit answer.
  final String scanId;
  final SignStatus status;

  /// Israel's time on the server when the sign was checked, "HH:MM".
  final String checkedAt;

  /// "HH:MM", or null when the sign does not say.
  final String? allowedUntil;

  /// Null means unknown, and is never shown as "no payment".
  final bool? paymentRequired;
  final String? permitZone;
  final String explanation;
  final List<SignEvidence> evidence;
  final MissingAction missingAction;

  /// Reads the answer strictly. A missing or unknown value throws, and the
  /// driver then sees a technical message, never a guess (FR-33).
  factory SignCheckResult.fromJson(Map<String, dynamic> json) {
    final status = SignStatus.values.asNameMap()[json['status']];
    final explanation = json['explanation_he'];
    if (status == null ||
        explanation is! String ||
        explanation.isEmpty ||
        json['schema_version'] != '1.0') {
      throw const FormatException('not a sign check answer');
    }
    final missing = (json['missing_information'] as List)
        .cast<Map<String, dynamic>>();
    if ((status == SignStatus.uncertain) != missing.isNotEmpty) {
      throw const FormatException('the answer contradicts itself');
    }
    final until = json['allowed_until_local'] as String?;
    return SignCheckResult(
      scanId: json['scan_id'] as String,
      status: status,
      checkedAt: _clock(json['evaluated_at_local'] as String),
      allowedUntil: until == null ? null : _clock(until),
      paymentRequired: json['payment_required'] as bool?,
      permitZone: json['required_permit_zone'] as String?,
      explanation: explanation,
      evidence: [
        for (final item
            in (json['observed_evidence'] as List)
                .cast<Map<String, dynamic>>())
          SignEvidence(
            kind: item['kind'] as String,
            text: item['text'] as String?,
            colors: (item['colors'] as List).cast<String>(),
          ),
      ],
      missingAction: missing.isEmpty
          ? MissingAction.none
          : MissingAction.fromJson(missing.first['action']),
    );
  }

  /// "19:00" from "2026-11-24T19:00:00+02:00". The text is cut and not
  /// converted, because it is already Israel's time, whatever time zone the
  /// phone is set to.
  static String _clock(String iso) {
    final match = RegExp(r'T(\d{2}:\d{2})').firstMatch(iso);
    if (match == null) throw const FormatException('not a time');
    return match.group(1)!;
  }
}
