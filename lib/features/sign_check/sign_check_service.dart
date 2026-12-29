import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'sign_check_result.dart';

/// Why a sign could not be checked. A technical problem is never shown as
/// an answer about the sign (FR-33).
enum SignCheckProblem {
  /// No network, a server problem, or no answer in time.
  unavailable,

  /// The driver used all of today's checks.
  dailyLimit,

  /// More than 15 minutes passed, so the photo has to be checked again.
  expired,

  /// The session ended.
  notLoggedIn,
}

class SignCheckException implements Exception {
  const SignCheckException(this.problem);

  final SignCheckProblem problem;

  /// Ready to show to the driver.
  String get message => switch (problem) {
    SignCheckProblem.unavailable =>
      'לא הצלחנו לבדוק את השלט כרגע. '
          'בדקו את החיבור לאינטרנט ונסו שוב.',
    SignCheckProblem.dailyLimit => 'נגמרו הבדיקות להיום. אפשר לנסות שוב מחר.',
    SignCheckProblem.expired => 'עבר יותר מדי זמן מהבדיקה. התחילו בדיקה חדשה.',
    SignCheckProblem.notLoggedIn => 'צריך להיכנס שוב לחשבון כדי לבדוק שלט.',
  };

  @override
  String toString() => 'SignCheckException: $problem';
}

/// Sends the photos to the server function `check-sign`, which reads the
/// sign with an AI model and decides by fixed rules (feature 7).
///
/// The app has no AI key and does not talk to the model (NFR-17).
class SignCheckService {
  SignCheckService({this.client});

  static const String functionName = 'check-sign';

  /// After this time the driver sees the technical message (NFR-16).
  static const Duration requestTimeout = Duration(seconds: 20);

  /// The first photo and up to two more (Q-17).
  static const int maxPhotos = 3;

  /// Can be passed in tests; when null the app's Supabase client is used.
  final SupabaseClient? client;

  /// Calls the server function and returns its JSON. Replaced in tests.
  Future<Object?> invoke(Map<String, dynamic> body) async {
    final supabase = client ?? Supabase.instance.client;
    final response = await supabase.functions
        .invoke(functionName, body: body)
        .timeout(requestTimeout);
    return response.data;
  }

  /// Checks [photos] (all of them together) against the time now in Israel.
  Future<SignCheckResult> check(List<Uint8List> photos, PermitAnswer permit) =>
      _call({
        'images': [for (final photo in photos) base64Encode(photo)],
        'permit': permit.toJson(),
      });

  /// Judges the same evidence again after a permit answer, without sending
  /// or taking a photo again (FR-32).
  Future<SignCheckResult> answerPermit(String scanId, PermitAnswer permit) =>
      _call({'scan_id': scanId, 'permit': permit.toJson()});

  Future<SignCheckResult> _call(Map<String, dynamic> body) async {
    try {
      return SignCheckResult.fromJson(
        await invoke(body) as Map<String, dynamic>,
      );
    } on FunctionException catch (error) {
      throw SignCheckException(switch (error.status) {
        401 => SignCheckProblem.notLoggedIn,
        410 => SignCheckProblem.expired,
        429 => SignCheckProblem.dailyLimit,
        _ => SignCheckProblem.unavailable,
      });
    } catch (_) {
      // No network, a timeout, or an answer that is not in the schema.
      throw const SignCheckException(SignCheckProblem.unavailable);
    }
  }
}
