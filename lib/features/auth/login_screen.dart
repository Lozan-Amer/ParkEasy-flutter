import 'package:flutter/material.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_colors.dart';
import 'auth_service.dart';
import 'auth_validators.dart';

/// S-1 · Login and sign-up screen (FR-1, US-1).
///
/// One screen with two modes: "כניסה" (email + password) and "הרשמה"
/// (display name + email + password). After a successful sign-in the
/// screen does NOT navigate: AuthGate notices the new session and opens
/// the map by itself.
class LoginScreen extends StatefulWidget {
  LoginScreen({super.key, required this.config, AuthService? authService})
    : authService = authService ?? AuthService();

  final AppConfig config;
  final AuthService authService;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _signUpMode = false;
  bool _loading = false;
  bool _passwordHidden = true;

  /// Error from the server, shown above the button.
  String? _error;

  /// Shown after a sign-up that still needs email confirmation.
  String? _notice;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _toggleMode() {
    setState(() {
      _signUpMode = !_signUpMode;
      _error = null;
      _notice = null;
    });
  }

  Future<void> _submit() async {
    // The button is disabled while loading, so a double tap sends once.
    if (_loading) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _loading = true;
      _error = null;
      _notice = null;
    });
    try {
      if (_signUpMode) {
        final outcome = await widget.authService.signUp(
          displayName: _nameController.text,
          email: _emailController.text,
          password: _passwordController.text,
        );
        if (outcome == SignUpOutcome.needsEmailConfirmation && mounted) {
          setState(() {
            _signUpMode = false;
            _notice =
                'נרשמת בהצלחה. שלחנו אימייל לאישור, '
                'ואחרי האישור אפשר להיכנס.';
          });
        }
      } else {
        await widget.authService.signIn(
          email: _emailController.text,
          password: _passwordController.text,
        );
      }
    } on AuthFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _Logo(),
                    const SizedBox(height: 12),
                    Text(
                      'ParkEasy',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: AppColors.oceanDeep,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _signUpMode ? 'יצירת חשבון חדש' : 'כניסה לחשבון',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 28),
                    if (_signUpMode) ...[
                      TextFormField(
                        key: const Key('auth-name'),
                        controller: _nameController,
                        enabled: !_loading,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'שם תצוגה',
                          helperText: 'השם שנהגים אחרים יראו ליד הדיווחים שלך',
                          prefixIcon: Icon(Icons.person_outline),
                          border: OutlineInputBorder(),
                        ),
                        validator: AuthValidators.displayName,
                      ),
                      const SizedBox(height: 14),
                    ],
                    TextFormField(
                      key: const Key('auth-email'),
                      controller: _emailController,
                      enabled: !_loading,
                      keyboardType: TextInputType.emailAddress,
                      textDirection: TextDirection.ltr,
                      autocorrect: false,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'אימייל',
                        prefixIcon: Icon(Icons.mail_outline),
                        border: OutlineInputBorder(),
                      ),
                      validator: AuthValidators.email,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      key: const Key('auth-password'),
                      controller: _passwordController,
                      enabled: !_loading,
                      obscureText: _passwordHidden,
                      textDirection: TextDirection.ltr,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        labelText: 'סיסמה',
                        prefixIcon: const Icon(Icons.lock_outline),
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          tooltip: _passwordHidden ? 'הצג סיסמה' : 'הסתר סיסמה',
                          icon: Icon(
                            _passwordHidden
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () => setState(
                            () => _passwordHidden = !_passwordHidden,
                          ),
                        ),
                      ),
                      validator: AuthValidators.password,
                    ),
                    const SizedBox(height: 16),
                    if (_notice != null)
                      _Banner(text: _notice!, color: AppColors.oceanTeal),
                    if (_error != null)
                      _Banner(text: _error!, color: theme.colorScheme.error),
                    FilledButton(
                      key: const Key('auth-submit'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
                      onPressed: _loading ? null : _submit,
                      child: _loading
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                              ),
                            )
                          : Text(_signUpMode ? 'הרשמה' : 'כניסה'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      key: const Key('auth-toggle'),
                      style: TextButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: _loading ? null : _toggleMode,
                      child: Text(
                        _signUpMode
                            ? 'כבר יש לך חשבון? לכניסה'
                            : 'אין לך חשבון? להרשמה',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 72,
        height: 72,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(
            colors: [AppColors.oceanTeal, AppColors.oceanMint],
          ),
        ),
        child: const Icon(Icons.location_on, color: Colors.white, size: 40),
      ),
    );
  }
}

/// A message above the button: a server error or a notice.
class _Banner extends StatelessWidget {
  const _Banner({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        liveRegion: true,
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(color: color, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
