import 'package:flutter/material.dart';
import 'colors.dart';

class KharchaTypography {
  static const String bodyFont = 'sans-serif';
  static const String monoFont = 'sans-serif';

  static const TextStyle headlineLg = TextStyle(
    fontFamily: bodyFont,
    fontSize: 32,
    height: 40 / 32,
    letterSpacing: -0.02 * 32,
    fontWeight: FontWeight.w700,
    color: KharchaColors.onSurface,
  );

  static const TextStyle headlineLgMobile = TextStyle(
    fontFamily: bodyFont,
    fontSize: 28,
    height: 36 / 28,
    fontWeight: FontWeight.w700,
    color: KharchaColors.onSurface,
  );

  static const TextStyle headlineMd = TextStyle(
    fontFamily: bodyFont,
    fontSize: 24,
    height: 32 / 24,
    letterSpacing: -0.01 * 24,
    fontWeight: FontWeight.w600,
    color: KharchaColors.onSurface,
  );

  static const TextStyle bodyLg = TextStyle(
    fontFamily: bodyFont,
    fontSize: 18,
    height: 28 / 18,
    fontWeight: FontWeight.w400,
    color: KharchaColors.onSurface,
  );

  static const TextStyle bodyMd = TextStyle(
    fontFamily: bodyFont,
    fontSize: 16,
    height: 24 / 16,
    fontWeight: FontWeight.w400,
    color: KharchaColors.onSurface,
  );

  static const TextStyle labelSm = TextStyle(
    fontFamily: monoFont,
    fontSize: 13,
    height: 18 / 13,
    letterSpacing: 0.04 * 13,
    fontWeight: FontWeight.w500,
    color: KharchaColors.primary,
    fontFeatures: [FontFeature.slashedZero()],
  );

  // --- Original design-system typography: everything except Login/SignUp
  // is built against this exact naming and the 'Inter' font (restored
  // verbatim from the initial commit), not derived from the newer
  // headline*/body*/label* tokens above.
  static const String fontFamily = 'sans-serif';

  static const TextStyle displayAmount = TextStyle(
    fontFamily: fontFamily,
    fontSize: 42,
    fontWeight: FontWeight.w700,
    color: KharchaColors.textPrimary,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const TextStyle titleLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 30,
    fontWeight: FontWeight.w700,
    color: KharchaColors.textPrimary,
  );

  static const TextStyle title = TextStyle(
    fontFamily: fontFamily,
    fontSize: 20,
    fontWeight: FontWeight.w600,
    color: KharchaColors.textPrimary,
  );

  static const TextStyle body = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w500,
    color: KharchaColors.textPrimary,
  );

  static const TextStyle caption = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: KharchaColors.textSecondary,
  );

  static const TextStyle tagLabel = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: FontWeight.w600,
    color: KharchaColors.textSecondary,
    letterSpacing: 0.3,
  );
}
