import 'package:supabase_flutter/supabase_flutter.dart';

/// What happened after a sign-up request.
enum SignUpOutcome {
  /// The account was created and the driver is logged in.
  signedIn,

  /// The account was created, but the email must be confirmed first.
  needsEmailConfirmation,
}

/// Thrown when signing in, signing up or signing out failed.
/// [message] is ready to show to the driver, in Hebrew.
class AuthFailure implements Exception {
  const AuthFailure(this.message);

  final String message;

  @override
  String toString() => 'AuthFailure: $message';
}

/// Sign-up, login and logout with Supabase Auth (FR-1, FR-3).
///
/// The screens never call Supabase directly. This keeps them simple and
/// lets the tests replace this class with a fake one.
class AuthService {
  AuthService({this.client});

  /// Can be passed in tests; when null the app's Supabase client is used.
  final SupabaseClient? client;

  GoTrueClient get _auth => (client ?? Supabase.instance.client).auth;

  /// Logs in with email and password (FR-1).
  /// On success AuthGate opens the map by itself.
  Future<void> signIn({required String email, required String password}) async {
    try {
      await _auth.signInWithPassword(email: email.trim(), password: password);
    } catch (error) {
      throw AuthFailure(messageFor(error));
    }
  }

  /// Creates an account (FR-1). The display name is saved in the user's
  /// metadata, and the database copies it to the `profiles` table.
  Future<SignUpOutcome> signUp({
    required String displayName,
    required String email,
    required String password,
  }) async {
    try {
      final response = await _auth.signUp(
        email: email.trim(),
        password: password,
        data: {'full_name': displayName.trim()},
      );
      return response.session != null
          ? SignUpOutcome.signedIn
          : SignUpOutcome.needsEmailConfirmation;
    } catch (error) {
      throw AuthFailure(messageFor(error));
    }
  }

  /// Logs out (FR-3). AuthGate then shows the login screen by itself.
  Future<void> signOut() async {
    try {
      await _auth.signOut();
    } catch (error) {
      throw AuthFailure(messageFor(error));
    }
  }

  /// Turns an error into a Hebrew message for the driver. The same text
  /// is used for a wrong email and a wrong password, so the screen does
  /// not reveal which accounts exist.
  static String messageFor(Object error) {
    if (error is AuthException) {
      final text = error.message.toLowerCase();
      if (text.contains('invalid login')) {
        return 'האימייל או הסיסמה שגויים.';
      }
      if (text.contains('already registered') ||
          text.contains('already exists')) {
        return 'כבר קיים חשבון עם האימייל הזה. אפשר להיכנס.';
      }
      if (text.contains('not confirmed')) {
        return 'צריך לאשר את האימייל לפני הכניסה. בדקו את תיבת הדואר.';
      }
      if (text.contains('rate limit') || text.contains('too many')) {
        return 'יותר מדי ניסיונות. נסו שוב בעוד כמה דקות.';
      }
      if (text.contains('password')) {
        return 'הסיסמה חלשה מדי. בחרו סיסמה של 6 תווים לפחות.';
      }
      return 'הפעולה נכשלה. נסו שוב.';
    }
    return 'אין חיבור לשרת. בדקו את החיבור לאינטרנט ונסו שוב.';
  }
}
