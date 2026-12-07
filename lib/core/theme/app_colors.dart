import 'package:flutter/material.dart';

/// Mobile Light/Dark surfaces using the shared IELTS Spells brand colors.
@immutable
class AppSemanticColors extends ThemeExtension<AppSemanticColors> {
  final Color canvas;
  final Color surface;
  final Color surfaceRaised;
  final Color surfaceSoft;
  final Color border;
  final Color borderSubtle;
  final Color textPrimary;
  final Color textMuted;
  final Color textSoft;
  final Color accent;
  final Color accentStrong;
  final Color accentSoft;
  final Color primaryAction;
  final Color primaryActionHover;
  final Color heroStart;
  final Color heroEnd;
  final Color goldSoft;
  final Color successSoft;
  final Color warningSoft;
  final Color errorSoft;
  final Color infoSoft;
  final bool isDark;

  Color get info => isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);
  Color get success =>
      isDark ? const Color(0xFF34D399) : const Color(0xFF059669);
  Color get warning =>
      isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
  Color get error => isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
  Color get gold => isDark ? const Color(0xFFFBBF24) : const Color(0xFFCA8A04);
  Color get brandStart =>
      isDark ? const Color(0xFF3E1826) : const Color(0xFF541C31);
  Color get brandEnd =>
      isDark ? const Color(0xFFBE4F74) : const Color(0xFFA83E5E);

  // Skill Accents synced with Web `StudentPracticePage` & `history/page.tsx`
  Color get readingAccent =>
      isDark ? const Color(0xFFE17A9B) : const Color(0xFF934C5E);
  Color get readingSoft =>
      isDark ? const Color(0xFF392630) : const Color(0xFFFFF4F6);
  Color get listeningAccent =>
      isDark ? const Color(0xFF7CA3F2) : const Color(0xFF486AA9);
  Color get listeningSoft =>
      isDark ? const Color(0xFF1F2B42) : const Color(0xFFF3F6FF);
  Color get writingAccent =>
      isDark ? const Color(0xFFF5A962) : const Color(0xFF9A5B22);
  Color get writingSoft =>
      isDark ? const Color(0xFF38271A) : const Color(0xFFFFF8EE);
  Color get speakingAccent =>
      isDark ? const Color(0xFFB394E8) : const Color(0xFF7957A2);
  Color get speakingSoft =>
      isDark ? const Color(0xFF2D2240) : const Color(0xFFF8F4FF);

  // Semantic convenience aliases used across feature screens
  Color get borderCard => border;
  Color get borderSoft => borderSubtle;
  Color get borderHighlight => primaryAction.withValues(alpha: 0.38);
  Color get surfaceMuted => surfaceSoft;
  Color get surfaceAlt => surfaceRaised;

  const AppSemanticColors({
    required this.canvas,
    required this.surface,
    required this.surfaceRaised,
    required this.surfaceSoft,
    required this.border,
    required this.borderSubtle,
    required this.textPrimary,
    required this.textMuted,
    required this.textSoft,
    required this.accent,
    required this.accentStrong,
    required this.accentSoft,
    required this.primaryAction,
    required this.primaryActionHover,
    required this.heroStart,
    required this.heroEnd,
    required this.goldSoft,
    required this.successSoft,
    required this.warningSoft,
    required this.errorSoft,
    required this.infoSoft,
    required this.isDark,
  });

  static const light = AppSemanticColors(
    canvas: Color(0xFFFFF6F9),
    surface: Color(0xFFFFFFFF),
    surfaceRaised: Color(0xFFFFEEF4),
    surfaceSoft: Color(0xFFFCE8F0),
    border: Color(0xFFF0DAE4),
    borderSubtle: Color(0xFFF7EAF0),
    textPrimary: Color(0xFF361D2C),
    textMuted: Color(0xFF6F636B),
    textSoft: Color(0xFF8E7E87),
    accent: Color(0xFF9C4262),
    accentStrong: Color(0xFF8C2A4D),
    accentSoft: Color(0xFFFBE2EC),
    primaryAction: Color(0xFFAF3660),
    primaryActionHover: Color(0xFF91274C),
    heroStart: Color(0xFFFFFFFF),
    heroEnd: Color(0xFFF6C6DA),
    goldSoft: Color(0xFFFEF9C3),
    successSoft: Color(0xFFE7F7EF),
    warningSoft: Color(0xFFFFF4E5),
    errorSoft: Color(0xFFFEECEE),
    infoSoft: Color(0xFFEEF5FF),
    isDark: false,
  );

  static const dark = AppSemanticColors(
    canvas: Color(0xFF171020),
    surface: Color(0xFF23192D),
    surfaceRaised: Color(0xFF2D203B),
    surfaceSoft: Color(0xFF362646),
    border: Color(0xFF473359),
    borderSubtle: Color(0xFF352644),
    textPrimary: Color(0xFFF7F1F6),
    textMuted: Color(0xFFCBBCD0),
    textSoft: Color(0xFF9B8AA3),
    accent: Color(0xFFE97EA2),
    accentStrong: Color(0xFFF6A5C2),
    accentSoft: Color(0xFF43263B),
    primaryAction: Color(0xFFC94A78),
    primaryActionHover: Color(0xFFDB608D),
    heroStart: Color(0xFF2B1D38),
    heroEnd: Color(0xFF3E223C),
    goldSoft: Color(0xFF3E3122),
    successSoft: Color(0xFF173B32),
    warningSoft: Color(0xFF3E2A1B),
    errorSoft: Color(0xFF45202E),
    infoSoft: Color(0xFF1E2B48),
    isDark: true,
  );

  @override
  AppSemanticColors copyWith({
    Color? canvas,
    Color? surface,
    Color? surfaceRaised,
    Color? surfaceSoft,
    Color? border,
    Color? borderSubtle,
    Color? textPrimary,
    Color? textMuted,
    Color? textSoft,
    Color? accent,
    Color? accentStrong,
    Color? accentSoft,
    Color? primaryAction,
    Color? primaryActionHover,
    Color? heroStart,
    Color? heroEnd,
    Color? goldSoft,
    Color? successSoft,
    Color? warningSoft,
    Color? errorSoft,
    Color? infoSoft,
    bool? isDark,
  }) {
    return AppSemanticColors(
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      surfaceRaised: surfaceRaised ?? this.surfaceRaised,
      surfaceSoft: surfaceSoft ?? this.surfaceSoft,
      border: border ?? this.border,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      textPrimary: textPrimary ?? this.textPrimary,
      textMuted: textMuted ?? this.textMuted,
      textSoft: textSoft ?? this.textSoft,
      accent: accent ?? this.accent,
      accentStrong: accentStrong ?? this.accentStrong,
      accentSoft: accentSoft ?? this.accentSoft,
      primaryAction: primaryAction ?? this.primaryAction,
      primaryActionHover: primaryActionHover ?? this.primaryActionHover,
      heroStart: heroStart ?? this.heroStart,
      heroEnd: heroEnd ?? this.heroEnd,
      goldSoft: goldSoft ?? this.goldSoft,
      successSoft: successSoft ?? this.successSoft,
      warningSoft: warningSoft ?? this.warningSoft,
      errorSoft: errorSoft ?? this.errorSoft,
      infoSoft: infoSoft ?? this.infoSoft,
      isDark: isDark ?? this.isDark,
    );
  }

  @override
  AppSemanticColors lerp(ThemeExtension<AppSemanticColors>? other, double t) {
    if (other is! AppSemanticColors) return this;
    return AppSemanticColors(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceRaised: Color.lerp(surfaceRaised, other.surfaceRaised, t)!,
      surfaceSoft: Color.lerp(surfaceSoft, other.surfaceSoft, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderSubtle: Color.lerp(borderSubtle, other.borderSubtle, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      textSoft: Color.lerp(textSoft, other.textSoft, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentStrong: Color.lerp(accentStrong, other.accentStrong, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      primaryAction: Color.lerp(primaryAction, other.primaryAction, t)!,
      primaryActionHover:
          Color.lerp(primaryActionHover, other.primaryActionHover, t)!,
      heroStart: Color.lerp(heroStart, other.heroStart, t)!,
      heroEnd: Color.lerp(heroEnd, other.heroEnd, t)!,
      goldSoft: Color.lerp(goldSoft, other.goldSoft, t)!,
      successSoft: Color.lerp(successSoft, other.successSoft, t)!,
      warningSoft: Color.lerp(warningSoft, other.warningSoft, t)!,
      errorSoft: Color.lerp(errorSoft, other.errorSoft, t)!,
      infoSoft: Color.lerp(infoSoft, other.infoSoft, t)!,
      isDark: t < 0.5 ? isDark : other.isDark,
    );
  }
}

class AppColors {
  static AppSemanticColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<AppSemanticColors>() ??
        (theme.brightness == Brightness.dark
            ? AppSemanticColors.dark
            : AppSemanticColors.light);
  }

  // Brand Rose-Maroon Theme (aligned with `globals.css` student workspace tokens)
  static const Color primary = Color(0xFFBD4F70); // --student-primary-action
  static const Color primaryLight = Color(0xFFE17A9B); // Dark rose highlight
  static const Color primaryDark = Color(0xFF723C4A); // --student-accent-strong
  static const Color primarySubtle = Color(0xFFF7E5EA); // --student-accent-soft
  static const Color primaryHover =
      Color(0xFFA83E5E); // --student-primary-action-hover

  // Secondary & Accents
  static const Color secondary = Color(0xFF894C5B); // --student-accent
  static const Color accent = Color(0xFFBD4F70);

  // Status & Gamification Colors
  static const Color flameOrange = Color(0xFFF76707);
  static const Color freezeBlue = Color(0xFF228BE6);
  static const Color gold = Color(0xFFF4C430);
  static const Color silver = Color(0xFF868E96);
  static const Color bronze = Color(0xFFE8590C);
  static const Color success = Color(0xFF318867); // --success
  static const Color warning = Color(0xFFFD7E14);
  static const Color error = Color(0xFFC95858); // --danger
  static const Color feverGlow = Color(0xFFBE4F74);

  // Warm Canvas & Surface Defaults (Light mode base)
  static const Color background = Color(0xFFF8F6F7); // --student-canvas
  static const Color backgroundWhite = Color(0xFFFFFFFF);
  static const Color surface = Color(0xFFFFFFFF); // --student-surface
  static const Color surfaceMuted = Color(0xFFF4EFEA); // --student-surface-soft
  static const Color surfaceElevated =
      Color(0xFFFDFBFB); // --student-surface-raised

  // Hairline Borders
  static const Color border = Color(0xFFE8E2D5); // --student-border
  static const Color borderLight = Color(0xFFF0E8ED); // --line
  static const Color borderCard = Color(0xFFE8E2D5);

  // Text Colors
  static const Color textPrimary = Color(0xFF1E1B18); // --student-text
  static const Color textSecondary = Color(0xFF6F676C); // --student-text-muted
  static const Color textTertiary = Color(0xFF857F7A); // --student-text-soft
  static const Color textOnPrimary = Colors.white;

  // Pills & Badges
  static const Color bluePillBg = Color(0xFFEFF6FF);
  static const Color bluePillText = Color(0xFF2563EB);
  static const Color orangePillBg = Color(0xFFFFF7ED);
  static const Color orangePillText = Color(0xFFEA580C);
  static const Color pinkPillBg = Color(0xFFF7E5EA);
  static const Color pinkPillText = Color(0xFF894C5B);

  // Leaderboard card
  static const Color goldCardBgStart = Color(0xFFFFF8E7);
  static const Color goldCardBgEnd = Color(0xFFFFEBD0);
  static const Color goldCardBorder = Color(0xFFFDE4C3);
  static const Color goldCardText = Color(0xFF422006);
}
