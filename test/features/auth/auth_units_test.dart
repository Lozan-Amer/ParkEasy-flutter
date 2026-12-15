import 'package:flutter_test/flutter_test.dart';
import 'package:parkeasy_app/features/auth/auth_service.dart';
import 'package:parkeasy_app/features/auth/auth_validators.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Unit tests of feature 4 (FR-1): field checks and error messages.

void main() {
  group('AuthValidators', () {
    test('email: empty and malformed are refused, a normal one passes', () {
      expect(AuthValidators.email(''), isNotNull);
      expect(AuthValidators.email('   '), isNotNull);
      expect(AuthValidators.email('driver'), isNotNull);
      expect(AuthValidators.email('driver@mail'), isNotNull);
      expect(AuthValidators.email('driver@mail.com'), isNull);
      expect(AuthValidators.email('  driver@mail.com  '), isNull);
    });

    test('password: at least 6 characters', () {
      expect(AuthValidators.password(null), isNotNull);
      expect(AuthValidators.password('12345'), isNotNull);
      expect(AuthValidators.password('123456'), isNull);
    });

    test('display name: 2 to 40 characters and never an email (NFR-7)', () {
      expect(AuthValidators.displayName(' a '), isNotNull);
      expect(AuthValidators.displayName('a' * 41), isNotNull);
      expect(AuthValidators.displayName('dana@mail.com'), isNotNull);
      expect(AuthValidators.displayName('דנה'), isNull);
    });
  });

  group('AuthService.messageFor', () {
    test('wrong email or password gives one message for both', () {
      expect(
        AuthService.messageFor(
          const AuthException('Invalid login credentials'),
        ),
        'האימייל או הסיסמה שגויים.',
      );
    });

    test('an existing account, an unconfirmed email and a rate limit', () {
      expect(
        AuthService.messageFor(const AuthException('User already registered')),
        contains('כבר קיים חשבון'),
      );
      expect(
        AuthService.messageFor(const AuthException('Email not confirmed')),
        contains('לאשר את האימייל'),
      );
      expect(
        AuthService.messageFor(
          const AuthException('Email rate limit exceeded'),
        ),
        contains('יותר מדי ניסיונות'),
      );
    });

    test('anything that is not an auth error is a connection problem', () {
      expect(
        AuthService.messageFor(Exception('socket closed')),
        contains('אין חיבור לשרת'),
      );
    });
  });
}
