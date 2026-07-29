import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../constants/colors.dart';
import '../constants/typography.dart';

class KharchaTheme {
  static ThemeData get dark {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: KharchaColors.background,
      fontFamily: KharchaTypography.fontFamily,
      colorScheme: const ColorScheme.dark(
        surface: KharchaColors.background,
        primary: KharchaColors.primary,
        secondary: KharchaColors.primary,
        error: KharchaColors.danger,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: KharchaColors.background,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
      textTheme: const TextTheme(
        displayLarge: KharchaTypography.displayAmount,
        headlineLarge: KharchaTypography.titleLarge,
        titleLarge: KharchaTypography.title,
        bodyMedium: KharchaTypography.body,
        bodySmall: KharchaTypography.caption,
        labelLarge: KharchaTypography.tagLabel,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: KharchaColors.primary,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
          elevation: 0,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: KharchaColors.textSecondary,
        ),
      ),
    );
  }
}
