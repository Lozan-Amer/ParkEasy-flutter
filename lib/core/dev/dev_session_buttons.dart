import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';

// TEMPORARY DEVELOPER TOOLS — not a product feature, not in any PRD.
//
// Reading reports requires a logged-in user (row-level security), but the
// real login (FR-1) and logout (FR-3) are Lozan's features. These buttons let
// each of us test our own features before the other's work is merged.
//
// They appear ONLY when both are true:
//   1. the app runs in debug mode (never in a release build), and
//   2. DEV_TEST_EMAIL and DEV_TEST_PASSWORD exist in the local .env file.
// Delete this file once Lozan's login and logout are merged.

/// Signs in with the test account from .env.
class DevSignInButton extends StatefulWidget {
  const DevSignInButton({super.key, required this.config});

  final AppConfig config;

  @override
  State<DevSignInButton> createState() => _DevSignInButtonState();
}

class _DevSignInButtonState extends State<DevSignInButton> {
  bool _loading = false;
  String? _error;

  Future<void> _signIn() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await Supabase.instance.client.auth.signInWithPassword(
        email: widget.config.devTestEmail,
        password: widget.config.devTestPassword,
      );
      // No navigation here: AuthGate switches to the map by itself.
    } on AuthException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'אין חיבור לשרת');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!kDebugMode || !widget.config.hasDevTestAccount) {
      return const SizedBox.shrink();
    }
    return Column(
      children: [
        OutlinedButton.icon(
          onPressed: _loading ? null : _signIn,
          icon: const Icon(Icons.bug_report_outlined),
          label: Text(_loading ? 'מתחבר…' : 'כניסת פיתוח (חשבון בדיקה)'),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    );
  }
}

/// Signs out (debug only). Lozan's FR-3 adds the real logout button.
class DevSignOutButton extends StatelessWidget {
  const DevSignOutButton({super.key, required this.config});

  final AppConfig config;

  @override
  Widget build(BuildContext context) {
    if (!kDebugMode || !config.hasDevTestAccount) {
      return const SizedBox.shrink();
    }
    return IconButton(
      tooltip: 'יציאת פיתוח',
      icon: const Icon(Icons.bug_report_outlined),
      onPressed: () => Supabase.instance.client.auth.signOut(),
    );
  }
}
