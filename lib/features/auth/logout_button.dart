import 'package:flutter/material.dart';

import 'auth_service.dart';

/// The logout button in the main screen's app bar (FR-3).
///
/// Asks for confirmation first, so a driver does not log out by mistake
/// while driving. After logout AuthGate shows the login screen by itself.
class LogoutButton extends StatefulWidget {
  LogoutButton({super.key, AuthService? authService})
    : authService = authService ?? AuthService();

  final AuthService authService;

  @override
  State<LogoutButton> createState() => _LogoutButtonState();
}

class _LogoutButtonState extends State<LogoutButton> {
  bool _busy = false;

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('לצאת מהחשבון?'),
        content: const Text('כדי לראות חניות ולדווח תצטרכו להיכנס שוב.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('ביטול'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('יציאה'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await widget.authService.signOut();
    } on AuthFailure catch (failure) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(failure.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'יציאה מהחשבון',
      icon: const Icon(Icons.logout),
      onPressed: _busy ? null : _logout,
    );
  }
}
