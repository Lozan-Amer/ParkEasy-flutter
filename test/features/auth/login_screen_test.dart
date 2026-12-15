import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parkeasy_app/core/config/app_config.dart';
import 'package:parkeasy_app/core/theme/app_theme.dart';
import 'package:parkeasy_app/features/auth/auth_service.dart';
import 'package:parkeasy_app/features/auth/login_screen.dart';
import 'package:parkeasy_app/features/auth/logout_button.dart';

import '../../helpers/auth_fakes.dart';

// Widget tests of S-1 (login and sign-up, FR-1, US-1) and of the logout
// button (FR-3), with a fake auth service.

const _config = AppConfig(
  supabaseUrl: 'https://example.supabase.co',
  supabaseKey: 'key',
  devTestEmail: '',
  devTestPassword: '',
);

Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  Size size = const Size(400, 800),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      locale: const Locale('he'),
      supportedLocales: const [Locale('he')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: home,
    ),
  );
  await tester.pump();
}

Future<void> _fill(
  WidgetTester tester, {
  String? name,
  required String email,
  required String password,
}) async {
  if (name != null) {
    await tester.enterText(find.byKey(const Key('auth-name')), name);
  }
  await tester.enterText(find.byKey(const Key('auth-email')), email);
  await tester.enterText(find.byKey(const Key('auth-password')), password);
}

Future<void> _submit(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('auth-submit')));
  await tester.tap(find.byKey(const Key('auth-submit')));
  await tester.pump();
}

void main() {
  group('S-1 · login', () {
    testWidgets('opens in login mode, without the name field', (tester) async {
      await _pump(
        tester,
        LoginScreen(config: _config, authService: FakeAuthService()),
      );

      expect(find.text('כניסה לחשבון'), findsOneWidget);
      expect(find.byKey(const Key('auth-name')), findsNothing);
      expect(find.text('כניסה'), findsOneWidget);
    });

    testWidgets('bad fields show errors and nothing is sent', (tester) async {
      final auth = FakeAuthService();
      await _pump(tester, LoginScreen(config: _config, authService: auth));

      await _fill(tester, email: 'not-an-email', password: '123');
      await _submit(tester);

      expect(find.text('כתובת האימייל לא תקינה'), findsOneWidget);
      expect(find.text('הסיסמה צריכה להכיל 6 תווים לפחות'), findsOneWidget);
      expect(auth.signIns, isEmpty);
    });

    testWidgets('valid fields call signIn once and do not navigate', (
      tester,
    ) async {
      final auth = FakeAuthService();
      await _pump(tester, LoginScreen(config: _config, authService: auth));

      await _fill(tester, email: 'dana@mail.com', password: 'secret1');
      await _submit(tester);
      await tester.pump();

      expect(auth.signIns, hasLength(1));
      expect(auth.signIns.single.email, 'dana@mail.com');
      // Still S-1: opening the map is AuthGate's job.
      expect(find.byType(LoginScreen), findsOneWidget);
    });

    testWidgets('wrong password: message shown, fields kept', (tester) async {
      final auth = FakeAuthService(
        failure: const AuthFailure('האימייל או הסיסמה שגויים.'),
      );
      await _pump(tester, LoginScreen(config: _config, authService: auth));

      await _fill(tester, email: 'dana@mail.com', password: 'wrong-pass');
      await _submit(tester);
      await tester.pump();

      expect(find.text('האימייל או הסיסמה שגויים.'), findsOneWidget);
      expect(find.text('dana@mail.com'), findsOneWidget);
    });

    testWidgets(
      'while waiting the button is disabled: a double tap sends once',
      (tester) async {
        final auth = FakeAuthService()..pending = Completer<void>();
        await _pump(tester, LoginScreen(config: _config, authService: auth));

        await _fill(tester, email: 'dana@mail.com', password: 'secret1');
        await _submit(tester);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        await tester.tap(
          find.byKey(const Key('auth-submit')),
          warnIfMissed: false,
        );
        await tester.pump();

        expect(auth.signIns, hasLength(1));
        auth.pending!.complete();
        await tester.pump();
        await tester.pump();
        expect(find.byType(CircularProgressIndicator), findsNothing);
      },
    );

    testWidgets('the eye button shows and hides the password', (tester) async {
      await _pump(
        tester,
        LoginScreen(config: _config, authService: FakeAuthService()),
      );

      EditableText field() => tester.widget<EditableText>(
        find.descendant(
          of: find.byKey(const Key('auth-password')),
          matching: find.byType(EditableText),
        ),
      );
      expect(field().obscureText, isTrue);
      await tester.tap(find.byTooltip('הצג סיסמה'));
      await tester.pump();
      expect(field().obscureText, isFalse);
    });
  });

  group('S-1 · sign-up', () {
    testWidgets('switching mode shows the name field', (tester) async {
      await _pump(
        tester,
        LoginScreen(config: _config, authService: FakeAuthService()),
      );

      await tester.tap(find.byKey(const Key('auth-toggle')));
      await tester.pump();

      expect(find.text('יצירת חשבון חדש'), findsOneWidget);
      expect(find.byKey(const Key('auth-name')), findsOneWidget);
      expect(find.text('הרשמה'), findsOneWidget);
    });

    testWidgets('a short name is refused', (tester) async {
      final auth = FakeAuthService();
      await _pump(tester, LoginScreen(config: _config, authService: auth));
      await tester.tap(find.byKey(const Key('auth-toggle')));
      await tester.pump();

      await _fill(
        tester,
        name: 'א',
        email: 'dana@mail.com',
        password: 'secret1',
      );
      await _submit(tester);

      expect(find.text('יש להזין שם (2 תווים לפחות)'), findsOneWidget);
      expect(auth.signUps, isEmpty);
    });

    testWidgets('valid fields call signUp with the display name', (
      tester,
    ) async {
      final auth = FakeAuthService();
      await _pump(tester, LoginScreen(config: _config, authService: auth));
      await tester.tap(find.byKey(const Key('auth-toggle')));
      await tester.pump();

      await _fill(
        tester,
        name: 'דנה',
        email: 'dana@mail.com',
        password: 'secret1',
      );
      await _submit(tester);
      await tester.pump();

      expect(auth.signUps.single.name, 'דנה');
      expect(auth.signUps.single.email, 'dana@mail.com');
    });

    testWidgets('email confirmation needed: notice shown, back to login', (
      tester,
    ) async {
      final auth = FakeAuthService(
        signUpOutcome: SignUpOutcome.needsEmailConfirmation,
      );
      await _pump(tester, LoginScreen(config: _config, authService: auth));
      await tester.tap(find.byKey(const Key('auth-toggle')));
      await tester.pump();

      await _fill(
        tester,
        name: 'דנה',
        email: 'dana@mail.com',
        password: 'secret1',
      );
      await _submit(tester);
      await tester.pump();

      expect(find.textContaining('שלחנו אימייל לאישור'), findsOneWidget);
      expect(find.text('כניסה לחשבון'), findsOneWidget);
    });

    testWidgets('an existing email shows the server message', (tester) async {
      final auth = FakeAuthService(
        failure: const AuthFailure(
          'כבר קיים חשבון עם האימייל הזה. אפשר להיכנס.',
        ),
      );
      await _pump(tester, LoginScreen(config: _config, authService: auth));
      await tester.tap(find.byKey(const Key('auth-toggle')));
      await tester.pump();

      await _fill(
        tester,
        name: 'דנה',
        email: 'dana@mail.com',
        password: 'secret1',
      );
      await _submit(tester);
      await tester.pump();

      expect(find.textContaining('כבר קיים חשבון'), findsOneWidget);
    });
  });

  testWidgets('NFR-9 · 320×568 with text at 200%: S-1 fits in both modes', (
    tester,
  ) async {
    await _pump(
      tester,
      LoginScreen(config: _config, authService: FakeAuthService()),
      size: const Size(320, 568),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.byKey(const Key('auth-toggle')));
    await tester.tap(find.byKey(const Key('auth-toggle')));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  group('FR-3 · logout button', () {
    Future<FakeAuthService> pumpButton(WidgetTester tester) async {
      final auth = FakeAuthService();
      await _pump(
        tester,
        Scaffold(
          appBar: AppBar(actions: [LogoutButton(authService: auth)]),
        ),
      );
      return auth;
    }

    testWidgets('asks first; "ביטול" keeps the driver logged in', (
      tester,
    ) async {
      final auth = await pumpButton(tester);

      await tester.tap(find.byTooltip('יציאה מהחשבון'));
      await tester.pumpAndSettle();
      expect(find.text('לצאת מהחשבון?'), findsOneWidget);
      await tester.tap(find.text('ביטול'));
      await tester.pumpAndSettle();

      expect(auth.signOuts, 0);
    });

    testWidgets('"יציאה" signs out once', (tester) async {
      final auth = await pumpButton(tester);

      await tester.tap(find.byTooltip('יציאה מהחשבון'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('יציאה'));
      await tester.pumpAndSettle();

      expect(auth.signOuts, 1);
    });

    testWidgets('a failed logout shows a message', (tester) async {
      final auth = await pumpButton(tester);
      auth.failure = const AuthFailure('אין חיבור לשרת.');

      await tester.tap(find.byTooltip('יציאה מהחשבון'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('יציאה'));
      await tester.pumpAndSettle();

      expect(find.text('אין חיבור לשרת.'), findsOneWidget);
    });
  });
}
