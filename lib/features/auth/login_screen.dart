import 'package:flutter/material.dart';

import '../../core/config/app_config.dart';
import '../../core/dev/dev_session_buttons.dart';

/// S-1 · Login and sign-up screen.
///
/// INTEGRATION (Lozan, FR-1 / US-1): this is a PLACEHOLDER.
/// Lozan replaces the body of this file with the real login / sign-up form.
/// Keep the class name `LoginScreen` and the `config` parameter, because
/// AuthGate creates it. After a successful sign-in, do NOT navigate:
/// AuthGate notices the new session and opens the map by itself.
class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key, required this.config});

  final AppConfig config;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'ParkEasy',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              const Text('מסך הכניסה וההרשמה ייבנה בפיצ׳ר של לוזאן (FR-1).'),
              const SizedBox(height: 32),
              // Shown only in debug builds with a test account in .env.
              DevSignInButton(config: config),
            ],
          ),
        ),
      ),
    );
  }
}
