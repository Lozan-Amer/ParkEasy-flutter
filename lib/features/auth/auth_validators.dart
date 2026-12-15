/// Checks of the login and sign-up fields (FR-1). Each method returns a
/// Hebrew error to show under the field, or null when the value is fine.
class AuthValidators {
  AuthValidators._(); // Only static members; never instantiated.

  static const int minPasswordLength = 6;
  static const int minNameLength = 2;
  static const int maxNameLength = 40;

  static final RegExp _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static String? email(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'יש להזין אימייל';
    if (!_emailPattern.hasMatch(text)) return 'כתובת האימייל לא תקינה';
    return null;
  }

  static String? password(String? value) {
    if ((value ?? '').length < minPasswordLength) {
      return 'הסיסמה צריכה להכיל $minPasswordLength תווים לפחות';
    }
    return null;
  }

  /// The display name is shown to other drivers, so it must not look
  /// like an email address (NFR-7).
  static String? displayName(String? value) {
    final text = value?.trim() ?? '';
    if (text.length < minNameLength) {
      return 'יש להזין שם ($minNameLength תווים לפחות)';
    }
    if (text.length > maxNameLength) {
      return 'השם ארוך מדי (עד $maxNameLength תווים)';
    }
    if (text.contains('@')) return 'השם לא יכול להיות כתובת אימייל';
    return null;
  }
}
