import 'package:flutter/material.dart';
import 'app_colors.dart';

class AppTheme {
  static ThemeData get lightTheme => _buildTheme(AppSemanticColors.light);

  static ThemeData get darkTheme => _buildTheme(AppSemanticColors.dark);

  static ThemeData _buildTheme(AppSemanticColors c) {
    final isDark = c.isDark;
    final baseTheme = isDark ? ThemeData.dark() : ThemeData.light();
    final bodyText = baseTheme.textTheme.apply(fontFamily: 'BeVietnamPro');
    const displayStyle = TextStyle(fontFamily: 'PlusJakartaSans');

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'BeVietnamPro',
      brightness: isDark ? Brightness.dark : Brightness.light,
      scaffoldBackgroundColor: c.canvas,
      extensions: <ThemeExtension<dynamic>>[c],
      colorScheme:
          (isDark ? const ColorScheme.dark() : const ColorScheme.light())
              .copyWith(
        primary: c.primaryAction,
        secondary: c.accent,
        surface: c.surface,
        error: AppColors.error,
        onPrimary: Colors.white,
        onSurface: c.textPrimary,
        outline: c.border,
      ),
      dividerColor: c.borderSubtle,
      textTheme: bodyText.copyWith(
        displayLarge: displayStyle.copyWith(
          color: c.textPrimary,
          fontSize: 32,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.6,
        ),
        displayMedium: displayStyle.copyWith(
          color: c.textPrimary,
          fontSize: 26,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
        ),
        headlineMedium: displayStyle.copyWith(
          color: c.textPrimary,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        titleLarge: displayStyle.copyWith(
          color: c.textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
        titleMedium: displayStyle.copyWith(
          color: c.textPrimary,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: bodyText.bodyLarge?.copyWith(color: c.textPrimary),
        bodyMedium: bodyText.bodyMedium?.copyWith(color: c.textMuted),
        bodySmall: bodyText.bodySmall?.copyWith(color: c.textSoft),
        labelLarge: displayStyle.copyWith(
          color: c.textPrimary,
          fontWeight: FontWeight.w700,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: c.canvas,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: displayStyle.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: c.textPrimary,
        ),
        iconTheme: IconThemeData(color: c.textPrimary),
      ),
      cardTheme: CardThemeData(
        color: c.surface,
        elevation: c.isDark ? 0 : 1,
        shadowColor: c.primaryAction.withValues(alpha: .13),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: c.border, width: 1),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: c.border, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.surfaceRaised,
        hintStyle: TextStyle(color: c.textSoft),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: c.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: c.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: c.primaryAction, width: 1.5),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: c.surfaceSoft,
        selectedColor: c.accentSoft,
        side: BorderSide(color: c.border),
        labelStyle: TextStyle(
            fontFamily: 'BeVietnamPro',
            color: c.textPrimary,
            fontWeight: FontWeight.w600),
      ),
      tabBarTheme: TabBarThemeData(
        dividerColor: Colors.transparent,
        indicatorSize: TabBarIndicatorSize.tab,
        indicator: BoxDecoration(
          color: c.accentSoft,
          borderRadius: BorderRadius.circular(18),
        ),
        indicatorColor: c.primaryAction,
        labelColor: c.accentStrong,
        unselectedLabelColor: c.textMuted,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: c.surface,
        indicatorColor: c.accentSoft,
        surfaceTintColor: Colors.transparent,
        iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
              color: states.contains(WidgetState.selected)
                  ? c.accent
                  : c.textMuted,
              size: 24,
            )),
        labelTextStyle: WidgetStatePropertyAll(TextStyle(
            fontFamily: 'BeVietnamPro',
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: c.textPrimary)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle:
              displayStyle.copyWith(fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? c.surfaceRaised : const Color(0xFF1E1B18),
        contentTextStyle:
            const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: c.primaryAction,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle:
              displayStyle.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.primaryAction,
          side: BorderSide(color: c.border, width: 1.2),
          minimumSize: const Size(0, 46),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: displayStyle.copyWith(
              fontSize: 14.5, fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.accentStrong,
          minimumSize: const Size(44, 44),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: displayStyle.copyWith(
              fontSize: 13.5, fontWeight: FontWeight.w700),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: c.borderSubtle,
        thickness: 1,
        space: 1,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: c.accentStrong,
        textColor: c.textPrimary,
        subtitleTextStyle:
            bodyText.bodySmall?.copyWith(color: c.textMuted, fontSize: 12.5),
        minVerticalPadding: 12,
      ),
    );
  }
}
