import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:parkeasy_app/features/sign_check/sign_check_result.dart';
import 'package:parkeasy_app/features/sign_check/sign_check_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/sign_check_fakes.dart';

// Unit tests of feature 7: reading the server's answer and its errors.

Future<SignCheckProblem?> _problemFor(Object answer) async {
  try {
    await FakeSignCheckService([
      answer,
    ]).check([tinyJpeg], const PermitAnswer.notSpecified());
    return null;
  } on SignCheckException catch (error) {
    return error.problem;
  }
}

void main() {
  group('reading the answer', () {
    test('a clear answer', () {
      final result = SignCheckResult.fromJson(signAnswer());

      expect(result.status, SignStatus.allowed);
      expect(result.allowedUntil, '19:00');
      expect(result.checkedAt, '18:00');
      expect(result.paymentRequired, isNull);
      expect(result.permitZone, '3');
      expect(result.evidence.single.label, contains('אזורי 3'));
    });

    test('an uncertain answer carries the action', () {
      final result = SignCheckResult.fromJson(
        uncertainAnswer(code: 'sign_cut_off', action: 'add_photo'),
      );

      expect(result.status, SignStatus.uncertain);
      expect(result.missingAction, MissingAction.addPhoto);
      expect(result.allowedUntil, isNull);
    });

    test('evidence without text gets a clear label', () {
      expect(const SignEvidence(kind: 'arrow').label, 'חץ על השלט');
      expect(
        const SignEvidence(kind: 'curb_marking', colors: ['red', 'white'])
            .label,
        'סימון על אבן השפה: אדום־לבן',
      );
      expect(
        const SignEvidence(kind: 'sign_text').label,
        'שלט שלא ניתן לקרוא',
      );
    });
  });

  group('FR-33: a technical problem is never an answer', () {
    test('an answer outside the schema', () async {
      final broken = <Object>[
        'not json',
        <String, dynamic>{},
        signAnswer(status: 'maybe'),
        signAnswer(explanation: ''),
        signAnswer()..['schema_version'] = '9',
        signAnswer()..remove('observed_evidence'),
        // Uncertain without saying what is missing.
        signAnswer(status: 'uncertain', until: null),
        // Allowed although something is missing.
        signAnswer(missingCode: 'x'),
        uncertainAnswer(action: 'dance'),
      ];
      for (final answer in broken) {
        expect(await _problemFor(answer), SignCheckProblem.unavailable);
      }
    });

    test('errors of the server and the network', () async {
      expect(
        await _problemFor(const FunctionException(status: 503)),
        SignCheckProblem.unavailable,
      );
      expect(
        await _problemFor(const FunctionException(status: 429)),
        SignCheckProblem.dailyLimit,
      );
      expect(
        await _problemFor(const FunctionException(status: 410)),
        SignCheckProblem.expired,
      );
      expect(
        await _problemFor(const FunctionException(status: 401)),
        SignCheckProblem.notLoggedIn,
      );
      expect(
        await _problemFor(TimeoutException('slow')),
        SignCheckProblem.unavailable,
      );
    });
  });

  group('what is sent', () {
    test('the photos and the permit, and nothing else', () async {
      final service = FakeSignCheckService([signAnswer()]);

      await service.check([tinyJpeg, tinyJpeg], const PermitAnswer.zone('3'));

      final request = service.requests.single;
      expect(request.keys, {'images', 'permit'});
      expect(request['images'], [
        base64Encode(tinyJpeg),
        base64Encode(tinyJpeg),
      ]);
      expect(request['permit'], {'kind': 'zone', 'zone': '3'});
    });

    test('a permit answer sends no photo (FR-32)', () async {
      final service = FakeSignCheckService([signAnswer()]);

      await service.answerPermit('scan-1', const PermitAnswer.none());

      expect(service.requests.single, {
        'scan_id': 'scan-1',
        'permit': {'kind': 'none'},
      });
    });
  });
}
