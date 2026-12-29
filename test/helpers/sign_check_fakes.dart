import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:parkeasy_app/core/media/photo_service.dart';
import 'package:parkeasy_app/features/sign_check/sign_check_service.dart';

// Fakes for feature 7 ("אפשר לחנות פה?"). No camera and no network.

/// A tiny real JPEG, so Image.memory can show it.
final Uint8List tinyJpeg = img.encodeJpg(img.Image(width: 8, height: 8));

/// Returns prepared photos, null ("went back") or a problem, one per call.
class FakePhotoService extends PhotoService {
  FakePhotoService([List<Object?>? answers])
    : _answers = Queue.of(answers ?? [tinyJpeg]);

  final Queue<Object?> _answers;
  final List<PhotoSource> sources = [];

  @override
  Future<Uint8List?> pick(PhotoSource source) async {
    sources.add(source);
    final answer = _answers.length > 1
        ? _answers.removeFirst()
        : _answers.first;
    if (answer is PhotoProblem) throw PhotoException(answer);
    return answer as Uint8List?;
  }
}

/// The real service with prepared server answers: a JSON map, or an error
/// to throw. Reading the answer and the error messages run for real.
class FakeSignCheckService extends SignCheckService {
  FakeSignCheckService(List<Object?> answers) : _answers = Queue.of(answers);

  final Queue<Object?> _answers;
  final List<Map<String, dynamic>> requests = [];

  /// Set to make the server wait (loading state, double taps).
  Completer<void>? pending;

  @override
  Future<Object?> invoke(Map<String, dynamic> body) async {
    requests.add(body);
    if (pending != null) await pending!.future;
    final answer = _answers.length > 1
        ? _answers.removeFirst()
        : _answers.first;
    if (answer is Exception) throw answer;
    return answer;
  }
}

/// An answer of the server function, by default "allowed until 19:00" for a
/// permit of zone 3 (scenario T-01 of the main PRD).
Map<String, dynamic> signAnswer({
  String status = 'allowed',
  String? until = '2026-12-08T19:00:00+02:00',
  bool? payment,
  String? zone = '3',
  String explanation = 'בשעה זו החניה מיועדת לבעלי תו לאזור 3.',
  String? missingCode,
  String action = 'none',
  List<Map<String, dynamic>>? evidence,
}) => {
  'schema_version': '1.0',
  'scan_id': 'scan-1',
  'evaluated_at_local': '2026-12-08T18:00:00+02:00',
  'permit_input': {'kind': 'not_specified'},
  'status': status,
  'allowed_until_local': until,
  'payment_required': payment,
  'required_permit_zone': zone,
  'matched_restrictions': <Map<String, dynamic>>[],
  'observed_evidence':
      evidence ??
      [
        {
          'kind': 'sign_text',
          'text': 'א׳–ה׳ 07:00–19:00 לבעלי תו אזורי 3 בלבד',
          'colors': <String>[],
        },
      ],
  'missing_information': [
    if (missingCode != null)
      {'code': missingCode, 'message_he': explanation, 'action': action},
  ],
  'explanation_he': explanation,
};

Map<String, dynamic> uncertainAnswer({
  String code = 'arrow_scope_unknown',
  String action = 'none',
  String explanation = 'לא ניתן לקבוע אם החץ חל על המקום.',
  String? zone,
}) => signAnswer(
  status: 'uncertain',
  until: null,
  zone: zone,
  missingCode: code,
  action: action,
  explanation: explanation,
);
