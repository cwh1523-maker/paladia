import 'package:flutter/material.dart';

class NexusColors {
  const NexusColors._();

  static const Color brandBlue = Color(0xFF26619C);
  static const Color brandBlueMid = Color(0xFF3783CF);
  static const Color brandBlueSoft = Color(0xFFA4C7E9);
  static const Color brandBlueMist = Color(0xFFB6D2ED);
  static const Color graphite = Color(0xFF252525);
  static const Color graphiteMuted = Color(0xFF616161);
  static const Color graphiteSoft = Color(0xFF818181);
  static const Color sourceAmber = Color(0xFFFCA311);
  static const Color noteLavender = Color(0xFF92A9E1);
  static const Color studioMagenta = Color(0xFF9C2661);

  // The dark workspace is grounded in the approved ink/navy/amber palette.
  // Canvas stays near-black for depth; #14213D is reserved for raised, usable
  // surfaces rather than being applied as a broad background wash.
  static const Color darkCanvas = Color(0xFF090B10);
  static const Color darkSurface = Color(0xFF101827);
  static const Color darkSurfaceRaised = Color(0xFF14213D);
  static const Color darkSurfaceStrong = Color(0xFF1B2A48);
  static const Color darkBorder = Color(0xFF34415B);
  static const Color darkTextPrimary = Color(0xFFFFFFFF);
  static const Color darkTextSecondary = Color(0xFFE5E5E5);
  static const Color darkTextMuted = Color(0xFFAEB7C5);

  static const Color lightCanvas = Color(0xFFF0F4F8);
  static const Color lightSurface = Color(0xFFF8FAFC);
  static const Color lightSurfaceTint = Color(0xFFE6EFF8);
  static const Color lightBorder = Color(0xFFC6D2DF);
  static const Color lightTextPrimary = Color(0xFF17212B);
  static const Color lightTextSecondary = Color(0xFF425466);
  static const Color lightTextMuted = Color(0xFF64748B);

  static const Color success = Color(0xFF2E8B57);
  static const Color warning = Color(0xFFE0A11B);
  static const Color danger = Color(0xFFC94F4F);
}

class NexusSpacing {
  const NexusSpacing._();

  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;
  static const double pageInset = 20;
  static const double minTouchTarget = 44;
}

class NexusRadius {
  const NexusRadius._();

  static const double sm = 6;
  static const double md = 10;
  static const double lg = 14;
  static const double xl = 16;
  static const double sheet = 22;
  static const double pill = 999;
}

class NexusMotion {
  const NexusMotion._();

  static const Duration quick = Duration(milliseconds: 160);
  static const Duration normal = Duration(milliseconds: 240);
  static const Duration emphasized = Duration(milliseconds: 360);
  static const Curve standard = Curves.easeOutCubic;
  static const Curve exit = Curves.easeInCubic;
}

@immutable
class AppThemeTokens extends ThemeExtension<AppThemeTokens> {
  const AppThemeTokens({
    required this.canvas,
    required this.surface,
    required this.surfaceTint,
    required this.surfaceRaised,
    required this.surfaceStrong,
    required this.border,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.textInverse,
    required this.brand,
    required this.brandAccent,
    required this.brandSoft,
    required this.source,
    required this.sourceSoft,
    required this.notes,
    required this.notesSoft,
    required this.studio,
    required this.studioSoft,
    required this.success,
    required this.warning,
    required this.danger,
    required this.disabled,
    required this.scrim,
    required this.brandGradient,
    required this.authBackgroundGradient,
  });

  final Color canvas;
  final Color surface;
  final Color surfaceTint;
  final Color surfaceRaised;
  final Color surfaceStrong;
  final Color border;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color textInverse;
  final Color brand;
  final Color brandAccent;
  final Color brandSoft;
  final Color source;
  final Color sourceSoft;
  final Color notes;
  final Color notesSoft;
  final Color studio;
  final Color studioSoft;
  final Color success;
  final Color warning;
  final Color danger;
  final Color disabled;
  final Color scrim;
  final LinearGradient brandGradient;
  final LinearGradient authBackgroundGradient;

  static const AppThemeTokens light = AppThemeTokens(
    canvas: NexusColors.lightCanvas,
    surface: NexusColors.lightSurface,
    surfaceTint: NexusColors.lightSurfaceTint,
    surfaceRaised: Color(0xFFFFFFFF),
    surfaceStrong: Color(0xFFE1EAF3),
    border: NexusColors.lightBorder,
    borderStrong: Color(0xFF9FAFBE),
    textPrimary: NexusColors.lightTextPrimary,
    textSecondary: NexusColors.lightTextSecondary,
    textMuted: NexusColors.lightTextMuted,
    textInverse: Colors.white,
    brand: NexusColors.brandBlue,
    brandAccent: NexusColors.brandBlueMid,
    brandSoft: NexusColors.brandBlueSoft,
    source: Color(0xFFB76500),
    sourceSoft: Color(0xFFFFE5B8),
    notes: Color(0xFF526C9D),
    notesSoft: Color(0xFFE0E8F6),
    studio: Color(0xFF8F1D55),
    studioSoft: Color(0xFFF1D8E4),
    success: Color(0xFF277A4B),
    warning: Color(0xFFB7791F),
    danger: Color(0xFFB94747),
    disabled: Color(0xFF94A3B8),
    scrim: Color(0x99000000),
    brandGradient: LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: [
        NexusColors.graphiteMuted,
        NexusColors.brandBlue,
        NexusColors.brandBlueMid,
      ],
    ),
    authBackgroundGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        NexusColors.lightCanvas,
        NexusColors.lightSurfaceTint,
        NexusColors.lightSurface,
      ],
    ),
  );

  static const AppThemeTokens dark = AppThemeTokens(
    canvas: NexusColors.darkCanvas,
    surface: NexusColors.darkSurface,
    surfaceTint: Color(0xFF111C2F),
    surfaceRaised: NexusColors.darkSurfaceRaised,
    surfaceStrong: NexusColors.darkSurfaceStrong,
    border: NexusColors.darkBorder,
    borderStrong: Color(0xFF52627D),
    textPrimary: NexusColors.darkTextPrimary,
    textSecondary: NexusColors.darkTextSecondary,
    textMuted: NexusColors.darkTextMuted,
    textInverse: NexusColors.lightTextPrimary,
    brand: NexusColors.brandBlue,
    brandAccent: NexusColors.brandBlueSoft,
    brandSoft: Color(0xFF1E304F),
    source: NexusColors.sourceAmber,
    sourceSoft: Color(0xFF3A2B10),
    notes: NexusColors.noteLavender,
    notesSoft: Color(0xFF222C47),
    studio: NexusColors.studioMagenta,
    studioSoft: Color(0xFF321728),
    success: Color(0xFF59B77C),
    warning: Color(0xFFF4BE4F),
    danger: Color(0xFFE36A6A),
    disabled: Color(0xFF596271),
    scrim: Color(0xB3000000),
    brandGradient: LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: [
        NexusColors.graphite,
        NexusColors.brandBlue,
        NexusColors.brandBlueMid,
      ],
    ),
    authBackgroundGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        NexusColors.darkCanvas,
        NexusColors.darkSurface,
        Color(0xFF162540),
      ],
    ),
  );

  @override
  AppThemeTokens copyWith({
    Color? canvas,
    Color? surface,
    Color? surfaceTint,
    Color? surfaceRaised,
    Color? surfaceStrong,
    Color? border,
    Color? borderStrong,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? textInverse,
    Color? brand,
    Color? brandAccent,
    Color? brandSoft,
    Color? source,
    Color? sourceSoft,
    Color? notes,
    Color? notesSoft,
    Color? studio,
    Color? studioSoft,
    Color? success,
    Color? warning,
    Color? danger,
    Color? disabled,
    Color? scrim,
    LinearGradient? brandGradient,
    LinearGradient? authBackgroundGradient,
  }) {
    return AppThemeTokens(
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      surfaceTint: surfaceTint ?? this.surfaceTint,
      surfaceRaised: surfaceRaised ?? this.surfaceRaised,
      surfaceStrong: surfaceStrong ?? this.surfaceStrong,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      textInverse: textInverse ?? this.textInverse,
      brand: brand ?? this.brand,
      brandAccent: brandAccent ?? this.brandAccent,
      brandSoft: brandSoft ?? this.brandSoft,
      source: source ?? this.source,
      sourceSoft: sourceSoft ?? this.sourceSoft,
      notes: notes ?? this.notes,
      notesSoft: notesSoft ?? this.notesSoft,
      studio: studio ?? this.studio,
      studioSoft: studioSoft ?? this.studioSoft,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      disabled: disabled ?? this.disabled,
      scrim: scrim ?? this.scrim,
      brandGradient: brandGradient ?? this.brandGradient,
      authBackgroundGradient:
          authBackgroundGradient ?? this.authBackgroundGradient,
    );
  }

  @override
  AppThemeTokens lerp(ThemeExtension<AppThemeTokens>? other, double t) {
    if (other is! AppThemeTokens) return this;
    return AppThemeTokens(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceTint: Color.lerp(surfaceTint, other.surfaceTint, t)!,
      surfaceRaised: Color.lerp(surfaceRaised, other.surfaceRaised, t)!,
      surfaceStrong: Color.lerp(surfaceStrong, other.surfaceStrong, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      textInverse: Color.lerp(textInverse, other.textInverse, t)!,
      brand: Color.lerp(brand, other.brand, t)!,
      brandAccent: Color.lerp(brandAccent, other.brandAccent, t)!,
      brandSoft: Color.lerp(brandSoft, other.brandSoft, t)!,
      source: Color.lerp(source, other.source, t)!,
      sourceSoft: Color.lerp(sourceSoft, other.sourceSoft, t)!,
      notes: Color.lerp(notes, other.notes, t)!,
      notesSoft: Color.lerp(notesSoft, other.notesSoft, t)!,
      studio: Color.lerp(studio, other.studio, t)!,
      studioSoft: Color.lerp(studioSoft, other.studioSoft, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      disabled: Color.lerp(disabled, other.disabled, t)!,
      scrim: Color.lerp(scrim, other.scrim, t)!,
      brandGradient: t < 0.5 ? brandGradient : other.brandGradient,
      authBackgroundGradient: t < 0.5
          ? authBackgroundGradient
          : other.authBackgroundGradient,
    );
  }
}

extension AppThemeTokenLookup on BuildContext {
  AppThemeTokens get nexusTokens {
    return Theme.of(this).extension<AppThemeTokens>() ?? AppThemeTokens.light;
  }
}
