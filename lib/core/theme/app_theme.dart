import 'package:flutter/material.dart';

import 'app_colors.dart';

/// One place for the app's look (Material 3 theme).
/// Screens use Theme.of(context) instead of hard-coded styles.
class AppTheme {
  AppTheme._();

  static ThemeData light() {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: AppColors.oceanTeal,
      primary: AppColors.oceanTeal,
      secondary: AppColors.oceanMint,
      surface: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.background,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.oceanDeep,
        foregroundColor: Colors.white,
        centerTitle: false,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.oceanDeep,
          foregroundColor: Colors.white,
          // NFR-9: touch targets of at least 48x48dp.
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }
}
