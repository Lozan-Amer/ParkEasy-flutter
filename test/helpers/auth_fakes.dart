import 'dart:async';

import 'package:parkeasy_app/features/auth/auth_service.dart';

// Fake service for feature 4 (login, sign-up, logout). No network: every
// answer is prepared by the test.

/// An auth service that records calls and fails on demand.
class FakeAuthService extends AuthService {
  FakeAuthService({this.failure, this.signUpOutcome = SignUpOutcome.signedIn});

  /// When set, every call throws it.
  AuthFailure? failure;
  SignUpOutcome signUpOutcome;

  /// Set to make calls wait (to test the loading state and double taps).
  Completer<void>? pending;

  final List<({String email, String password})> signIns = [];
  final List<({String name, String email, String password})> signUps = [];
  int signOuts = 0;

  Future<void> _answer() async {
    if (pending != null) await pending!.future;
    if (failure != null) throw failure!;
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    signIns.add((email: email, password: password));
    await _answer();
  }

  @override
  Future<SignUpOutcome> signUp({
    required String displayName,
    required String email,
    required String password,
  }) async {
    signUps.add((name: displayName, email: email, password: password));
    await _answer();
    return signUpOutcome;
  }

  @override
  Future<void> signOut() async {
    signOuts++;
    await _answer();
  }
}
