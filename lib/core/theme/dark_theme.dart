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
        onPrimary: KharchaColors.onPrimary,
        secondary: KharchaColors.secondary,
        onSecondary: KharchaColors.onSecondary,
        tertiary: KharchaColors.tertiary,
        onTertiary: KharchaColors.onTertiary,
        onSurface: KharchaColors.onSurface,
        outline: KharchaColors.outlineVariant,
        error: KharchaColors.danger,
      ),
      dividerColor: KharchaColors.outlineVariant.withValues(alpha: 0.55),
      focusColor: KharchaColors.primary.withValues(alpha: 0.18),
      splashColor: KharchaColors.primary.withValues(alpha: 0.1),
      visualDensity: VisualDensity.standard,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.linux: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.fuchsia: FadeUpwardsPageTransitionsBuilder(),
        },
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: KharchaColors.background,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
      cardTheme: const CardThemeData(
        color: KharchaColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: KharchaColors.surfaceElevated,
        modalBackgroundColor: KharchaColors.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: KharchaColors.textMuted,
        dragHandleSize: Size(36, 4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: KharchaColors.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        titleTextStyle: KharchaTypography.title.copyWith(
          color: KharchaColors.textPrimary,
        ),
        contentTextStyle: KharchaTypography.body.copyWith(
          color: KharchaColors.textSecondary,
          height: 1.5,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? KharchaColors.background
              : KharchaColors.textSecondary,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? KharchaColors.primary
              : KharchaColors.surfaceBright,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: KharchaColors.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: KharchaColors.surface,
        headerForegroundColor: KharchaColors.textPrimary,
        dayForegroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? KharchaColors.background
              : KharchaColors.textPrimary,
        ),
        dayBackgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? KharchaColors.primary
              : Colors.transparent,
        ),
        todayForegroundColor: const WidgetStatePropertyAll(
          KharchaColors.primary,
        ),
        todayBorder: const BorderSide(color: KharchaColors.primary),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: KharchaColors.primary,
        foregroundColor: KharchaColors.onPrimary,
        elevation: 0,
        shape: CircleBorder(),
      ),
      textTheme: const TextTheme(
        displayLarge: KharchaTypography.displayAmount,
        headlineLarge: KharchaTypography.titleLarge,
        titleLarge: KharchaTypography.title,
        bodyMedium: KharchaTypography.body,
        bodySmall: KharchaTypography.caption,
        labelLarge: KharchaTypography.tagLabel,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: KharchaColors.surfaceBright,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(
            color: KharchaColors.primary,
            width: 1.5,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: KharchaColors.danger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: KharchaColors.danger, width: 2),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: KharchaColors.primary,
          foregroundColor: KharchaColors.onPrimary,
          minimumSize: const Size(48, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          elevation: 0,
          visualDensity: VisualDensity.standard,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: KharchaColors.primary,
          minimumSize: const Size(48, 48),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: KharchaColors.primary,
          side: const BorderSide(color: KharchaColors.outlineVariant),
          minimumSize: const Size(48, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: KharchaColors.surfaceElevated,
        contentTextStyle: KharchaTypography.body,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}
