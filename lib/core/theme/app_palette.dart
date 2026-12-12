import 'package:flutter/material.dart';
import 'app_colors.dart';

enum AppColorRole {
  background,
  surface,
  subtle,
  text,
  secondaryText,
  muted,
  border,
  outline,
  accent,
  accentFill,
  accentBorder,
  danger,
  dangerFill,
  warning,
  warningFill,
  secondary,
  secondaryFill,
}

/// Appearance-aware roles. Brand artwork and on-brand white remain deliberate
/// constants; content surfaces, labels and control tints adapt to appearance.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.background,
    required this.surface,
    required this.elevated,
    required this.surfaceSubtle,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.border,
    required this.outline,
    required this.accent,
    required this.accentFill,
    required this.accentBorder,
    required this.danger,
    required this.dangerFill,
    required this.warning,
    required this.warningFill,
    required this.secondary,
    required this.secondaryFill,
    required this.isDark,
  });

  final Color background, surface, elevated, surfaceSubtle;
  final Color textPrimary, textSecondary, textMuted, border, outline;
  final Color accent, accentFill, accentBorder, danger, dangerFill;
  final Color warning, warningFill, secondary, secondaryFill;
  final bool isDark;

  static const light = AppPalette(
    background: AppColors.background,
    surface: AppColors.surface,
    elevated: AppColors.surface,
    surfaceSubtle: AppColors.surfaceSubtle,
    textPrimary: AppColors.textPrimary,
    textSecondary: AppColors.textSecondary,
    textMuted: AppColors.textMuted,
    border: AppColors.borderSubtle,
    outline: AppColors.outlineVariant,
    accent: AppColors.primary,
    accentFill: AppColors.primaryLight,
    accentBorder: AppColors.primaryBorder,
    danger: AppColors.error,
    dangerFill: AppColors.errorContainer,
    warning: AppColors.warning,
    warningFill: AppColors.warningLight,
    secondary: AppColors.secondary,
    secondaryFill: Color(0xFFE4EDF0),
    isDark: false,
  );
  static const dark = AppPalette(
    background: Color(0xFF111410),
    surface: Color(0xFF1D211B),
    elevated: Color(0xFF2D3227),
    surfaceSubtle: Color(0xFF252B20),
    textPrimary: Color(0xFFFAF5EA),
    textSecondary: Color(0xFFD2D5BA),
    textMuted: Color(0xFFB2B69D),
    border: Color(0xFF3B4233),
    outline: Color(0xFF697357),
    accent: Color(0xFFC3D68F),
    accentFill: Color(0xFF353E21),
    accentBorder: Color(0xFF5C7038),
    danger: Color(0xFFFFAC99),
    dangerFill: Color(0xFF482C27),
    warning: Color(0xFFFFBC80),
    warningFill: Color(0xFF422F20),
    secondary: Color(0xFFA3C9DF),
    secondaryFill: Color(0xFF223643),
    isDark: true,
  );

  static AppPalette of(BuildContext context) =>
      Theme.of(context).extension<AppPalette>() ??
      (Theme.of(context).brightness == Brightness.dark ? dark : light);

  /// Resolve legacy component colours through the active theme.
  static Color adapt(BuildContext context, Color original, AppColorRole role) {
    final p = of(context);
    if (original.a == 0) return original;
    return switch (role) {
      AppColorRole.background => p.background,
      AppColorRole.surface => p.surface,
      AppColorRole.subtle => p.surfaceSubtle,
      AppColorRole.text => p.textPrimary,
      AppColorRole.secondaryText => p.textSecondary,
      AppColorRole.muted => p.textMuted,
      AppColorRole.border => p.border,
      AppColorRole.outline => p.outline,
      AppColorRole.accent => p.accent,
      AppColorRole.accentFill => p.accentFill,
      AppColorRole.accentBorder => p.accentBorder,
      AppColorRole.danger => p.danger,
      AppColorRole.dangerFill => p.dangerFill,
      AppColorRole.warning => p.warning,
      AppColorRole.warningFill => p.warningFill,
      AppColorRole.secondary => p.secondary,
      AppColorRole.secondaryFill => p.secondaryFill,
    };
  }

  @override
  AppPalette copyWith({
    Color? background,
    Color? surface,
    Color? elevated,
    Color? surfaceSubtle,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? border,
    Color? outline,
    Color? accent,
    Color? accentFill,
    Color? accentBorder,
    Color? danger,
    Color? dangerFill,
    Color? warning,
    Color? warningFill,
    Color? secondary,
    Color? secondaryFill,
    bool? isDark,
  }) => AppPalette(
    background: background ?? this.background,
    surface: surface ?? this.surface,
    elevated: elevated ?? this.elevated,
    surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
    textPrimary: textPrimary ?? this.textPrimary,
    textSecondary: textSecondary ?? this.textSecondary,
    textMuted: textMuted ?? this.textMuted,
    border: border ?? this.border,
    outline: outline ?? this.outline,
    accent: accent ?? this.accent,
    accentFill: accentFill ?? this.accentFill,
    accentBorder: accentBorder ?? this.accentBorder,
    danger: danger ?? this.danger,
    dangerFill: dangerFill ?? this.dangerFill,
    warning: warning ?? this.warning,
    warningFill: warningFill ?? this.warningFill,
    secondary: secondary ?? this.secondary,
    secondaryFill: secondaryFill ?? this.secondaryFill,
    isDark: isDark ?? this.isDark,
  );

  @override
  AppPalette lerp(covariant AppPalette? other, double t) {
    if (other == null) return this;
    Color blend(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppPalette(
      background: blend(background, other.background),
      surface: blend(surface, other.surface),
      elevated: blend(elevated, other.elevated),
      surfaceSubtle: blend(surfaceSubtle, other.surfaceSubtle),
      textPrimary: blend(textPrimary, other.textPrimary),
      textSecondary: blend(textSecondary, other.textSecondary),
      textMuted: blend(textMuted, other.textMuted),
      border: blend(border, other.border),
      outline: blend(outline, other.outline),
      accent: blend(accent, other.accent),
      accentFill: blend(accentFill, other.accentFill),
      accentBorder: blend(accentBorder, other.accentBorder),
      danger: blend(danger, other.danger),
      dangerFill: blend(dangerFill, other.dangerFill),
      warning: blend(warning, other.warning),
      warningFill: blend(warningFill, other.warningFill),
      secondary: blend(secondary, other.secondary),
      secondaryFill: blend(secondaryFill, other.secondaryFill),
      isDark: t < .5 ? isDark : other.isDark,
    );
  }
}
