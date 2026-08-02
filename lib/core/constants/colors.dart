import 'package:flutter/material.dart';

class KharchaColors {
  // background/surface/primary are shared by both the original app-wide
  // palette and the newer Login/SignUp redesign - the original values win
  // since the rest of the app is built against them.
  static const Color background = Color(0xFF0F1117);
  static const Color surface = Color(0xFF1C1F2E);
  static const Color surfaceDim = Color(0xFF051424);
  static const Color surfaceBright = Color(0xFF2C3A4C);
  
  static const Color surfaceContainerLowest = Color(0xFF010F1F);
  static const Color surfaceContainerLow = Color(0xFF0D1C2D);
  static const Color surfaceContainer = Color(0xFF122131);
  static const Color surfaceContainerHigh = Color(0xFF1C2B3C);
  static const Color surfaceContainerHighest = Color(0xFF273647);

  static const Color primary = Color(0xFF4F6FFF);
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

  // --- Original design-system colors: everything except Login/SignUp is
  // built against these exact values (restored verbatim from the initial
  // commit), not derived from the newer tokens above.
  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFF9497B0);
  static const Color textMuted = Color(0xFF5A5D72);
  static const Color border = Color(0xFF2A2D40);
  static const Color surfaceElevated = Color(0xFF252840);
  static const Color success = Color(0xFF00C896);
  static const Color danger = Color(0xFFFF5C5C);
  static const Color warning = Color(0xFFFFB020);

  static const Color tagPersonalBg = Color(0xFF252840);
  static const Color tagPersonalText = Color(0xFF9497B0);
  static const Color tagWorkBg = Color(0xFF4F6FFF);
  static const Color tagWorkText = Color(0xFFFFFFFF);
  static const Color tagOfficialBg = Color(0xFF1A3A5C);
  static const Color tagOfficialText = Color(0xFF4F9EFF);
  static const Color tagBusinessBg = Color(0xFF1A3C2A);
  static const Color tagBusinessText = Color(0xFF00C896);
}
