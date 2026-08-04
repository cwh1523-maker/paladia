import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nexus/app/app_theme_tokens.dart';

class AppTheme {
  const AppTheme._();

  static const AppThemeTokens lightTokens = AppThemeTokens.light;
  static const AppThemeTokens darkTokens = AppThemeTokens.dark;

  // Backward-compatible aliases for screens that predate the token layer.
  static const Color darkCanvas = NexusColors.darkCanvas;
  static const Color darkPanel = NexusColors.darkSurfaceRaised;
  static const Color darkPanelRaised = NexusColors.darkSurfaceStrong;
  static const Color primaryAccent = NexusColors.brandBlueSoft;
  static const Color primaryAccentStrong = NexusColors.brandBlue;
  static const Color secondaryAccent = NexusColors.studioMagenta;
  static const Color sourceAccent = NexusColors.sourceAmber;
  static const Color notesAccent = NexusColors.noteLavender;
  static const Color warmSurface = NexusColors.lightCanvas;
  static const Color warmSurfaceRaised = NexusColors.lightSurface;
  static const Color textPrimary = NexusColors.lightTextPrimary;
  static const Color textMuted = NexusColors.lightTextMuted;
  static const Color outlineSoft = NexusColors.lightBorder;
  static const Color success = NexusColors.success;
  static const Color warning = NexusColors.warning;
  static const Color error = NexusColors.danger;

  static LinearGradient get authBackgroundGradient {
    return darkTokens.authBackgroundGradient;
  }

  static ThemeData get light => _buildTheme(lightTokens, Brightness.light);

  static ThemeData get dark => _buildTheme(darkTokens, Brightness.dark);

  static SystemUiOverlayStyle systemOverlayStyleFor(
    AppThemeTokens tokens,
    Brightness brightness,
  ) {
    final isDark = brightness == Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: brightness,
      systemNavigationBarColor: tokens.canvas,
      systemNavigationBarDividerColor: tokens.canvas,
      systemNavigationBarIconBrightness:
          isDark ? Brightness.light : Brightness.dark,
    );
  }

  static ThemeData _buildTheme(AppThemeTokens tokens, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final systemOverlayStyle = systemOverlayStyleFor(tokens, brightness);
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: tokens.brand,
          brightness: brightness,
        ).copyWith(
          primary: tokens.brand,
          onPrimary: Colors.white,
          secondary: tokens.studio,
          onSecondary: Colors.white,
          tertiary: tokens.source,
          onTertiary: NexusColors.lightTextPrimary,
          surface: tokens.surface,
          onSurface: tokens.textPrimary,
          surfaceContainerHighest: tokens.surfaceRaised,
          error: tokens.danger,
          onError: Colors.white,
          outline: tokens.border,
          outlineVariant: tokens.border.withValues(alpha: isDark ? 0.55 : 0.72),
        );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: tokens.canvas,
      dividerColor: tokens.border.withValues(alpha: isDark ? 0.52 : 0.7),
      extensions: <ThemeExtension<dynamic>>[tokens],
      textTheme: TextTheme(
        headlineMedium: TextStyle(
          fontSize: 30,
          fontWeight: FontWeight.w700,
          letterSpacing: 0,
          color: tokens.textPrimary,
        ),
        titleLarge: TextStyle(
          fontSize: 21,
          fontWeight: FontWeight.w700,
          letterSpacing: 0,
          color: tokens.textPrimary,
        ),
        titleMedium: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
          color: tokens.textPrimary,
        ),
        bodyLarge: TextStyle(
          fontSize: 16,
          height: 1.5,
          letterSpacing: 0,
          color: tokens.textPrimary,
        ),
        bodyMedium: TextStyle(
          fontSize: 14,
          height: 1.45,
          letterSpacing: 0,
          color: tokens.textSecondary,
        ),
        bodySmall: TextStyle(
          fontSize: 12,
          height: 1.35,
          letterSpacing: 0,
          color: tokens.textMuted,
        ),
        labelLarge: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
          color: tokens.textPrimary,
        ),
        labelMedium: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
          color: tokens.textSecondary,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: tokens.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: systemOverlayStyle,
      ),
      cardTheme: CardThemeData(
        color: tokens.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NexusRadius.xl),
          side: BorderSide(color: tokens.border, width: 1),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: tokens.surfaceRaised,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NexusRadius.sheet),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: tokens.surfaceRaised,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: tokens.scrim,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(NexusRadius.sheet),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark
            ? tokens.surfaceStrong
            : NexusColors.darkSurfaceStrong,
        contentTextStyle: const TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NexusRadius.lg),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: tokens.brandSoft,
          foregroundColor: isDark
              ? tokens.textPrimary
              : NexusColors.lightTextPrimary,
          disabledBackgroundColor: tokens.disabled.withValues(alpha: 0.42),
          disabledForegroundColor: tokens.textMuted,
          minimumSize: const Size.fromHeight(NexusSpacing.minTouchTarget),
          padding: const EdgeInsets.symmetric(
            horizontal: NexusSpacing.lg,
            vertical: NexusSpacing.md,
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            letterSpacing: 0,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(NexusRadius.lg),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: tokens.textPrimary,
          minimumSize: const Size.fromHeight(NexusSpacing.minTouchTarget),
          side: BorderSide(color: tokens.border),
          padding: const EdgeInsets.symmetric(
            horizontal: NexusSpacing.lg,
            vertical: NexusSpacing.md,
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(NexusRadius.lg),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: tokens.brand,
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? tokens.surface : tokens.canvas,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: NexusSpacing.md,
          vertical: 18,
        ),
        labelStyle: TextStyle(color: tokens.textMuted),
        helperStyle: TextStyle(color: tokens.textMuted),
        errorMaxLines: 2,
        prefixIconColor: tokens.textMuted,
        suffixIconColor: tokens.textMuted,
        border: _inputBorder(tokens.border),
        enabledBorder: _inputBorder(tokens.border),
        focusedBorder: _inputBorder(tokens.brand, width: 1.5),
        errorBorder: _inputBorder(tokens.danger),
        focusedErrorBorder: _inputBorder(tokens.danger, width: 1.5),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return tokens.brand;
          }
          return Colors.transparent;
        }),
        checkColor: WidgetStateProperty.all(Colors.white),
        side: BorderSide(color: tokens.border),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NexusRadius.sm),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: tokens.brand),
    );
  }

  static OutlineInputBorder _inputBorder(Color color, {double width = 1}) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(NexusRadius.lg),
      borderSide: BorderSide(color: color, width: width),
    );
  }
}
