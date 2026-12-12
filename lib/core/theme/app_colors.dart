import 'package:flutter/material.dart';

/// Semantic brand colors and centralized palette for ExpenCircle.
/// Single source of truth for the app's visual styling.
class AppColors {
  AppColors._();

  // --- Primary Brand: Olive ---
  static const Color primary = Color(0xFF586524);
  static const Color primaryDark = Color(0xFF414C1B);
  static const Color primaryDeep = Color(0xFF252C10);
  static const Color primaryContainer = Color(0xFF657635);
  static const Color onPrimary = Colors.white;
  static const Color onPrimaryContainer = Color(0xFFFFFAEF);
  static const Color primaryLight = Color(0xFFECECCE);
  static const Color primaryFill = Color(0xFFF4F3DF);
  static const Color primaryBorder = Color(0xFFD3D9AC);
  static const Color primaryBorderMedium = Color(0xFFB9CA85);

  // --- Secondary: Storm blue ---
  static const Color secondary = Color(0xFF426F8C);
  static const Color secondaryContainer = Color(0xFF6289A1);
  static const Color onSecondary = Colors.white;

  // --- Tertiary: Slate ---
  static const Color tertiary = Color(0xFF587986);
  static const Color tertiaryContainer = Color(0xFF7195A2);

  // --- Backgrounds & Surfaces ---
  static const Color background = Color(0xFFFAF3EB);
  static const Color surface = Color(0xFFFFF9F1);
  static const Color surfaceSubtle = Color(0xFFF5EDE1);

  // --- Text & Typography ---
  static const Color textPrimary = Color(0xFF212510);
  static const Color textSecondary = Color(0xFF484D33);
  static const Color textMuted = Color(0xFF68694D);

  // --- Outlines & Dividers ---
  static const Color outline = Color(0xFF68694D);
  static const Color outlineVariant = Color(0xFFC9C3AB);
  static const Color borderSubtle = Color(0xFFE8DDCE);

  // --- Status & Accents ---
  static const Color success = Color(0xFF586524);
  static const Color successDark = Color(0xFF414C1B);
  static const Color successLight = Color(0xFFECECCE);
  static const Color successFill = Color(0xFFF4F3DF);
  static const Color successBorder = Color(0xFFD3D9AC);
  static const Color onSuccess = Colors.white;

  // Accents & Badges
  static const Color accentMint = Color(0xFFC4D68F);
  static const Color onAccentMint = Color(0xFF1E250F);
  static const Color warning = Color(0xFFA74D1B);
  static const Color warningLight = Color(0xFFFCE8D2);
  static const Color warningBorder = Color(0xFFEAC3A1);
  static const Color error = Color(0xFFA63832);
  static const Color errorContainer = Color(0xFFFBE0D8);
  static const Color errorBorder = Color(0xFFE9B2A5);
}
