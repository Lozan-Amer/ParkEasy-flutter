/// Reads the app's configuration from build-time values.
///
/// The values come from a local `.env` file that is NOT in GitHub.
/// Run the app with:
///   flutter run --dart-define-from-file=.env
///
/// See `.env.example` for the list of keys.
class AppConfig {
  const AppConfig({required this.supabaseUrl, required this.supabaseKey});

  /// Reads all values that were passed with --dart-define-from-file.
  factory AppConfig.fromEnvironment() {
    return const AppConfig(
      supabaseUrl: String.fromEnvironment('SUPABASE_URL'),
      supabaseKey: String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
    );
  }

  /// Address of the shared Supabase project (from the prototype).
  final String supabaseUrl;

  /// Public (publishable / anon) key of the Supabase project.
  /// Data is protected by the database's row-level security rules.
  final String supabaseKey;

  /// True when the values needed to talk to Supabase are present.
  bool get isValid =>
      supabaseUrl.startsWith('https://') && supabaseKey.isNotEmpty;
}
