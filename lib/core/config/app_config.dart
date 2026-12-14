/// Reads the app's configuration from build-time values.
///
/// The values come from a local `.env` file that is NOT in GitHub.
/// Run the app with:
///   flutter run --dart-define-from-file=.env
///
/// See `.env.example` for the list of keys.
class AppConfig {
  const AppConfig({
    required this.supabaseUrl,
    required this.supabaseKey,
    required this.devTestEmail,
    required this.devTestPassword,
  });

  /// Reads all values that were passed with --dart-define-from-file.
  factory AppConfig.fromEnvironment() {
    return const AppConfig(
      supabaseUrl: String.fromEnvironment('SUPABASE_URL'),
      supabaseKey: String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
      devTestEmail: String.fromEnvironment('DEV_TEST_EMAIL'),
      devTestPassword: String.fromEnvironment('DEV_TEST_PASSWORD'),
    );
  }

  /// Address of the shared Supabase project (from the prototype).
  final String supabaseUrl;

  /// Public (publishable / anon) key of the Supabase project.
  /// Data is protected by the database's row-level security rules.
  final String supabaseKey;

  /// Optional test account, used only by the temporary developer
  /// sign-in button until Lozan's login screen is merged.
  final String devTestEmail;
  final String devTestPassword;

  /// True when the values needed to talk to Supabase are present.
  bool get isValid =>
      supabaseUrl.startsWith('https://') && supabaseKey.isNotEmpty;

  /// True when a developer test account was configured.
  bool get hasDevTestAccount =>
      devTestEmail.isNotEmpty && devTestPassword.isNotEmpty;
}
