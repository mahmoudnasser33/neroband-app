import 'package:flutter/material.dart';

/// Custom color extension holding the exact NeroBand Dark & Light palettes.
class NeroColors extends ThemeExtension<NeroColors> {
  final Color scaffoldBg;
  final Color cardBg;
  final Color cardBorder;
  final Color surfaceAlt;
  final Color navBg;
  final Color navBorder;
  final Color primary;
  final Color cyan;
  final Color purple;
  final Color heart;
  final Color success;
  final Color warning;
  final Color danger;
  final Color textPrimary;
  final Color textSecondary;
  final Color divider;
  final Color ringTrack;
  final Color toggleTrackOff;

  const NeroColors({
    required this.scaffoldBg,
    required this.cardBg,
    required this.cardBorder,
    required this.surfaceAlt,
    required this.navBg,
    required this.navBorder,
    required this.primary,
    required this.cyan,
    required this.purple,
    required this.heart,
    required this.success,
    required this.warning,
    required this.danger,
    required this.textPrimary,
    required this.textSecondary,
    required this.divider,
    required this.ringTrack,
    required this.toggleTrackOff,
  });

  static const dark = NeroColors(
    scaffoldBg: Color(0xFF060D1F),
    cardBg: Color(0xFF0F1B33),
    cardBorder: Color(0xFF1D2E4F),
    surfaceAlt: Color(0xFF13223F),
    navBg: Color(0xFF091326),
    navBorder: Color(0xFF162542),
    primary: Color(0xFF2F6BFF),
    cyan: Color(0xFF00D4FF),
    purple: Color(0xFF8B5CF6),
    heart: Color(0xFFFF4D6D),
    success: Color(0xFF10D98D),
    warning: Color(0xFFF59E0B),
    danger: Color(0xFFEF4444),
    textPrimary: Color(0xFFF8FAFC),
    textSecondary: Color(0xFF8FA3C4),
    divider: Color(0xFF1B2B4A),
    ringTrack: Color(0xFF1E2F4F),
    toggleTrackOff: Color(0xFF2D3E5E),
  );

  static const light = NeroColors(
    scaffoldBg: Color(0xFFF1F5FB),
    cardBg: Color(0xFFFFFFFF),
    cardBorder: Color(0xFFE2E9F5),
    surfaceAlt: Color(0xFFEEF3FA),
    navBg: Color(0xFFFFFFFF),
    navBorder: Color(0xFFE2E9F5),
    primary: Color(0xFF2563EB),
    cyan: Color(0xFF06B6D4),
    purple: Color(0xFF7C3AED),
    heart: Color(0xFFF43F5E),
    success: Color(0xFF10B981),
    warning: Color(0xFFD97706),
    danger: Color(0xFFDC2626),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF64748B),
    divider: Color(0xFFE7EDF6),
    ringTrack: Color(0xFFE2E8F0),
    toggleTrackOff: Color(0xFFCBD5E1),
  );

  @override
  NeroColors copyWith({
    Color? scaffoldBg,
    Color? cardBg,
    Color? cardBorder,
    Color? surfaceAlt,
    Color? navBg,
    Color? navBorder,
    Color? primary,
    Color? cyan,
    Color? purple,
    Color? heart,
    Color? success,
    Color? warning,
    Color? danger,
    Color? textPrimary,
    Color? textSecondary,
    Color? divider,
    Color? ringTrack,
    Color? toggleTrackOff,
  }) {
    return NeroColors(
      scaffoldBg: scaffoldBg ?? this.scaffoldBg,
      cardBg: cardBg ?? this.cardBg,
      cardBorder: cardBorder ?? this.cardBorder,
      surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      navBg: navBg ?? this.navBg,
      navBorder: navBorder ?? this.navBorder,
      primary: primary ?? this.primary,
      cyan: cyan ?? this.cyan,
      purple: purple ?? this.purple,
      heart: heart ?? this.heart,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      divider: divider ?? this.divider,
      ringTrack: ringTrack ?? this.ringTrack,
      toggleTrackOff: toggleTrackOff ?? this.toggleTrackOff,
    );
  }

  @override
  NeroColors lerp(ThemeExtension<NeroColors>? other, double t) {
    if (other is! NeroColors) return this;
    return NeroColors(
      scaffoldBg: Color.lerp(scaffoldBg, other.scaffoldBg, t)!,
      cardBg: Color.lerp(cardBg, other.cardBg, t)!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
      surfaceAlt: Color.lerp(surfaceAlt, other.surfaceAlt, t)!,
      navBg: Color.lerp(navBg, other.navBg, t)!,
      navBorder: Color.lerp(navBorder, other.navBorder, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      cyan: Color.lerp(cyan, other.cyan, t)!,
      purple: Color.lerp(purple, other.purple, t)!,
      heart: Color.lerp(heart, other.heart, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      ringTrack: Color.lerp(ringTrack, other.ringTrack, t)!,
      toggleTrackOff: Color.lerp(toggleTrackOff, other.toggleTrackOff, t)!,
    );
  }
}

extension NeroThemeContext on BuildContext {
  NeroColors get nero => Theme.of(this).extension<NeroColors>()!;
  bool get isDarkMode => Theme.of(this).brightness == Brightness.dark;
}

class AppTheme {
  static ThemeData darkTheme() {
    const c = NeroColors.dark;
    return ThemeData(
      brightness: Brightness.dark,
      useMaterial3: true,
      scaffoldBackgroundColor: c.scaffoldBg,
      colorScheme: ColorScheme.dark(
        primary: c.primary,
        secondary: c.cyan,
        surface: c.cardBg,
        error: c.danger,
        onPrimary: Colors.white,
        onSurface: c.textPrimary,
      ),
      fontFamilyFallback: const ['Cairo', 'Tajawal', 'Roboto', 'sans-serif'],
      extensions: const [NeroColors.dark],
    );
  }

  static ThemeData lightTheme() {
    const c = NeroColors.light;
    return ThemeData(
      brightness: Brightness.light,
      useMaterial3: true,
      scaffoldBackgroundColor: c.scaffoldBg,
      colorScheme: ColorScheme.light(
        primary: c.primary,
        secondary: c.cyan,
        surface: c.cardBg,
        error: c.danger,
        onPrimary: Colors.white,
        onSurface: c.textPrimary,
      ),
      fontFamilyFallback: const ['Cairo', 'Tajawal', 'Roboto', 'sans-serif'],
      extensions: const [NeroColors.light],
    );
  }
}
