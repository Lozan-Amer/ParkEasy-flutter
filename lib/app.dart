import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/config/app_config.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/config_error_screen.dart';
import 'features/auth/auth_gate.dart';

/// The root widget: theme, Hebrew language and right-to-left layout.
class ParkEasyApp extends StatelessWidget {
  const ParkEasyApp({super.key, required this.config});

  final AppConfig config;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ParkEasy',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      // NFR-9: the whole interface is in Hebrew, right to left.
      // Setting the Hebrew locale makes Flutter lay everything out RTL
      // and translates built-in texts (e.g. "Cancel" in dialogs).
      locale: const Locale('he'),
      supportedLocales: const [Locale('he')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: config.isValid
          ? AuthGate(config: config)
          : const ConfigErrorScreen(),
    );
  }
}
