import 'package:flutter/material.dart';

class KharchaColors {
  static const Color background = Color(0xFF051424);
  static const Color surface = Color(0xFF051424);
  static const Color surfaceDim = Color(0xFF051424);
  static const Color surfaceBright = Color(0xFF2C3A4C);
  
  static const Color surfaceContainerLowest = Color(0xFF010F1F);
  static const Color surfaceContainerLow = Color(0xFF0D1C2D);
  static const Color surfaceContainer = Color(0xFF122131);
  static const Color surfaceContainerHigh = Color(0xFF1C2B3C);
  static const Color surfaceContainerHighest = Color(0xFF273647);

  static const Color primary = Color(0xFFB2C5FF);
  static const Color onPrimary = Color(0xFF002B74);
  static const Color primaryContainer = Color(0xFF5D8BFF);
  static const Color onPrimaryContainer = Color(0xFF002566);
  
  static const Color secondary = Color(0xFFBCC7DE);
  static const Color onSecondary = Color(0xFF263143);
  static const Color secondaryContainer = Color(0xFF3E495D);
  static const Color onSecondaryContainer = Color(0xFFAEB9D0);

  static const Color tertiary = Color(0xFFBEC6E0);
  static const Color onTertiary = Color(0xFF283044);
  
  static const Color error = Color(0xFFFFB4AB);
  static const Color onError = Color(0xFF690005);
  
  static const Color outline = Color(0xFF8D90A0);
  static const Color outlineVariant = Color(0xFF434654);
  
  static const Color onSurface = Color(0xFFD4E4FA);
  static const Color onSurfaceVariant = Color(0xFFC3C6D6);
  static const Color inverseSurface = Color(0xFFD4E4FA);
  static const Color inversePrimary = Color(0xFF0955D2);

  // Glass effect simulation
  static const Color glassBackground = Color(0xB3122131); // rgba(18, 33, 49, 0.7)
  static const Color glassBorder = Color(0x14FFFFFF);     // rgba(255, 255, 255, 0.08)

  // --- Original design-system names, kept as aliases: most of the app was
  // built against this semantic naming (textPrimary/danger/border/etc.)
  // rather than the Material-3-style tokens above, which only the login
  // screen's redesign uses so far.
  static const Color textPrimary = onSurface;
  static const Color textSecondary = onSurfaceVariant;
  static const Color textMuted = outline;
  static const Color border = outlineVariant;
  static const Color surfaceElevated = surfaceContainerHigh;
  static const Color success = Color(0xFF4ADE80);
  static const Color danger = Color(0xFFFF5252);
  static const Color warning = Color(0xFFFFB74D);

  static const Color tagPersonalBg = Color(0x33B2C5FF);
  static const Color tagPersonalText = primary;
  static const Color tagWorkBg = Color(0x33C9A9FF);
  static const Color tagWorkText = Color(0xFFC9A9FF);
  static const Color tagBusinessBg = Color(0x3381F5A8);
  static const Color tagBusinessText = Color(0xFF81F5A8);
  static const Color tagOfficialBg = Color(0x33FFCF86);
  static const Color tagOfficialText = Color(0xFFFFCF86);
}
