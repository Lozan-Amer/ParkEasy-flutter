import 'package:flutter_test/flutter_test.dart';
import 'package:parkeasy_app/app.dart';
import 'package:parkeasy_app/core/config/app_config.dart';

void main() {
  const emptyConfig = AppConfig(
    supabaseUrl: '',
    supabaseKey: '',
    devTestEmail: '',
    devTestPassword: '',
  );

  testWidgets('shows a clear message when the .env settings are missing', (
    tester,
  ) async {
    await tester.pumpWidget(const ParkEasyApp(config: emptyConfig));

    expect(find.text('חסרות הגדרות חיבור לשרת'), findsOneWidget);
  });

  group('AppConfig', () {
    test('is not valid without URL and key', () {
      expect(emptyConfig.isValid, isFalse);
      expect(emptyConfig.hasDevTestAccount, isFalse);
    });

    test('is valid with an https URL and a key', () {
      const config = AppConfig(
        supabaseUrl: 'https://example.supabase.co',
        supabaseKey: 'public-key',
        devTestEmail: '',
        devTestPassword: '',
      );
      expect(config.isValid, isTrue);
    });
  });
}
