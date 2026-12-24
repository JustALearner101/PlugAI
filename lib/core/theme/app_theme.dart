import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

enum AppThemeOption { system, light, dark, amoled }

@immutable
class PlugAiColors extends ThemeExtension<PlugAiColors> {
  const PlugAiColors({
    required this.canvas,
    required this.surface,
    required this.surfaceElevated,
    required this.drawerBg,
    required this.userBubble,
    required this.composerBg,
    required this.border,
    required this.borderSubtle,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.accentPrimary,
    required this.accentOnPrimary,
    required this.accentWarm,
    required this.codeBg,
    required this.codeHeaderBg,
    required this.reasoningRail,
    required this.success,
    required this.warning,
    required this.danger,
  });

  final Color canvas;
  final Color surface;
  final Color surfaceElevated;
  final Color drawerBg;
  final Color userBubble;
  final Color composerBg;
  final Color border;
  final Color borderSubtle;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color accentPrimary;
  final Color accentOnPrimary;
  final Color accentWarm;
  final Color codeBg;
  final Color codeHeaderBg;
  final Color reasoningRail;
  final Color success;
  final Color warning;
  final Color danger;

  static const light = PlugAiColors(
    canvas: Color(0xFFFFFFFF),
    surface: Color(0xFFF7F7F8),
    surfaceElevated: Color(0xFFF0F0F3),
    drawerBg: Color(0xFFF9F9FA),
    userBubble: Color(0xFFF2F2F4),
    composerBg: Color(0xFFF4F4F6),
    border: Color(0xFFE4E4E7),
    borderSubtle: Color(0xFFEEEEF1),
    textPrimary: Color(0xFF0D0D0D),
    textSecondary: Color(0xFF63636B),
    textTertiary: Color(0xFF9898A1),
    accentPrimary: Color(0xFF0D0D0D),
    accentOnPrimary: Color(0xFFFFFFFF),
    accentWarm: Color(0xFFC96442),
    codeBg: Color(0xFFF6F6F8),
    codeHeaderBg: Color(0xFFECECF0),
    reasoningRail: Color(0xFFD4D4D8),
    success: Color(0xFF15803D),
    warning: Color(0xFFB45309),
    danger: Color(0xFFDC2626),
  );

  static const dark = PlugAiColors(
    canvas: Color(0xFF171717),
    surface: Color(0xFF212121),
    surfaceElevated: Color(0xFF2B2B2B),
    drawerBg: Color(0xFF111111),
    userBubble: Color(0xFF2F2F2F),
    composerBg: Color(0xFF262626),
    border: Color(0xFF333333),
    borderSubtle: Color(0xFF262626),
    textPrimary: Color(0xFFECECEC),
    textSecondary: Color(0xFF9B9BA1),
    textTertiary: Color(0xFF6B6B73),
    accentPrimary: Color(0xFFFFFFFF),
    accentOnPrimary: Color(0xFF0D0D0D),
    accentWarm: Color(0xFFD97757),
    codeBg: Color(0xFF111113),
    codeHeaderBg: Color(0xFF1D1D20),
    reasoningRail: Color(0xFF3F3F46),
    success: Color(0xFF22C55E),
    warning: Color(0xFFF59E0B),
    danger: Color(0xFFEF4444),
  );

  static const amoled = PlugAiColors(
    canvas: Color(0xFF000000),
    surface: Color(0xFF0D0D0D),
    surfaceElevated: Color(0xFF171717),
    drawerBg: Color(0xFF000000),
    userBubble: Color(0xFF1A1A1A),
    composerBg: Color(0xFF121212),
    border: Color(0xFF242424),
    borderSubtle: Color(0xFF1A1A1A),
    textPrimary: Color(0xFFF2F2F2),
    textSecondary: Color(0xFF8E8E93),
    textTertiary: Color(0xFF5E5E64),
    accentPrimary: Color(0xFFFFFFFF),
    accentOnPrimary: Color(0xFF000000),
    accentWarm: Color(0xFFD97757),
    codeBg: Color(0xFF08080A),
    codeHeaderBg: Color(0xFF141417),
    reasoningRail: Color(0xFF2E2E33),
    success: Color(0xFF22C55E),
    warning: Color(0xFFF59E0B),
    danger: Color(0xFFEF4444),
  );

  @override
  PlugAiColors copyWith({
    Color? canvas,
    Color? surface,
    Color? surfaceElevated,
    Color? drawerBg,
    Color? userBubble,
    Color? composerBg,
    Color? border,
    Color? borderSubtle,
    Color? textPrimary,
    Color? textSecondary,
    Color? textTertiary,
    Color? accentPrimary,
    Color? accentOnPrimary,
    Color? accentWarm,
    Color? codeBg,
    Color? codeHeaderBg,
    Color? reasoningRail,
    Color? success,
    Color? warning,
    Color? danger,
  }) {
    return PlugAiColors(
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      drawerBg: drawerBg ?? this.drawerBg,
      userBubble: userBubble ?? this.userBubble,
      composerBg: composerBg ?? this.composerBg,
      border: border ?? this.border,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textTertiary: textTertiary ?? this.textTertiary,
      accentPrimary: accentPrimary ?? this.accentPrimary,
      accentOnPrimary: accentOnPrimary ?? this.accentOnPrimary,
      accentWarm: accentWarm ?? this.accentWarm,
      codeBg: codeBg ?? this.codeBg,
      codeHeaderBg: codeHeaderBg ?? this.codeHeaderBg,
      reasoningRail: reasoningRail ?? this.reasoningRail,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
    );
  }

  @override
  PlugAiColors lerp(ThemeExtension<PlugAiColors>? other, double t) {
    if (other is! PlugAiColors) return this;
    return PlugAiColors(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      drawerBg: Color.lerp(drawerBg, other.drawerBg, t)!,
      userBubble: Color.lerp(userBubble, other.userBubble, t)!,
      composerBg: Color.lerp(composerBg, other.composerBg, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderSubtle: Color.lerp(borderSubtle, other.borderSubtle, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textTertiary: Color.lerp(textTertiary, other.textTertiary, t)!,
      accentPrimary: Color.lerp(accentPrimary, other.accentPrimary, t)!,
      accentOnPrimary: Color.lerp(accentOnPrimary, other.accentOnPrimary, t)!,
      accentWarm: Color.lerp(accentWarm, other.accentWarm, t)!,
      codeBg: Color.lerp(codeBg, other.codeBg, t)!,
      codeHeaderBg: Color.lerp(codeHeaderBg, other.codeHeaderBg, t)!,
      reasoningRail: Color.lerp(reasoningRail, other.reasoningRail, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
    );
  }
}

extension PlugAiThemeContext on BuildContext {
  PlugAiColors get colors =>
      Theme.of(this).extension<PlugAiColors>() ?? PlugAiColors.dark;

  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}

class AppTheme {
  AppTheme._();

  static ThemeData light() => _build(
        brightness: Brightness.light,
        palette: PlugAiColors.light,
      );

  static ThemeData dark() => _build(
        brightness: Brightness.dark,
        palette: PlugAiColors.dark,
      );

  static ThemeData amoled() => _build(
        brightness: Brightness.dark,
        palette: PlugAiColors.amoled,
      );

  static ThemeData _build({
    required Brightness brightness,
    required PlugAiColors palette,
  }) {
    final isDark = brightness == Brightness.dark;

    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: palette.accentPrimary,
      onPrimary: palette.accentOnPrimary,
      secondary: palette.accentWarm,
      onSecondary: Colors.white,
      error: palette.danger,
      onError: Colors.white,
      surface: palette.canvas,
      onSurface: palette.textPrimary,
      surfaceContainerHighest: palette.surfaceElevated,
      onSurfaceVariant: palette.textSecondary,
      outline: palette.border,
      outlineVariant: palette.borderSubtle,
    );

    final baseText = isDark
        ? Typography.material2021().white
        : Typography.material2021().black;

    final textTheme = baseText.copyWith(
      headlineMedium: TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.5,
        height: 1.25,
        color: palette.textPrimary,
      ),
      headlineSmall: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.4,
        height: 1.3,
        color: palette.textPrimary,
      ),
      titleLarge: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.3,
        height: 1.3,
        color: palette.textPrimary,
      ),
      titleMedium: TextStyle(
        fontSize: 15.5,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        height: 1.35,
        color: palette.textPrimary,
      ),
      titleSmall: TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
        color: palette.textPrimary,
      ),
      bodyLarge: TextStyle(
        fontSize: 15.5,
        fontWeight: FontWeight.w400,
        height: 1.58,
        color: palette.textPrimary,
      ),
      bodyMedium: TextStyle(
        fontSize: 14.5,
        fontWeight: FontWeight.w400,
        height: 1.5,
        color: palette.textPrimary,
      ),
      bodySmall: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w400,
        height: 1.4,
        color: palette.textSecondary,
      ),
      labelLarge: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        letterSpacing: -0.1,
        color: palette.textPrimary,
      ),
      labelMedium: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: palette.textSecondary,
      ),
      labelSmall: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.1,
        color: palette.textTertiary,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: palette.canvas,
      canvasColor: palette.canvas,
      dividerColor: palette.borderSubtle,
      textTheme: textTheme,
      extensions: [palette],
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: palette.canvas,
        foregroundColor: palette.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        systemOverlayStyle: isDark
            ? SystemUiOverlayStyle.light.copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: palette.canvas,
              )
            : SystemUiOverlayStyle.dark.copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: palette.canvas,
              ),
        titleTextStyle: textTheme.titleMedium,
      ),
      drawerTheme: DrawerThemeData(
        backgroundColor: palette.drawerBg,
        elevation: 0,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        dragHandleColor: palette.border,
        dragHandleSize: const Size(36, 4),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: palette.borderSubtle),
        ),
      ),
      cardTheme: CardThemeData(
        color: palette.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: palette.borderSubtle),
        ),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.surfaceElevated,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        hintStyle: TextStyle(color: palette.textTertiary, fontSize: 14.5),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: palette.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: palette.borderSubtle),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: palette.textSecondary, width: 1.2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: palette.danger),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: palette.accentPrimary,
          foregroundColor: palette.accentOnPrimary,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: palette.textPrimary,
          side: BorderSide(color: palette.border),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: palette.textPrimary,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: palette.accentPrimary,
        inactiveTrackColor: palette.border,
        thumbColor: palette.accentPrimary,
        overlayColor: palette.accentPrimary.withValues(alpha: 0.12),
        trackHeight: 2.5,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return palette.accentOnPrimary;
          }
          return palette.textSecondary;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return palette.accentPrimary;
          }
          return palette.surfaceElevated;
        }),
        trackOutlineColor: WidgetStateProperty.all(palette.border),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? const Color(0xFF2B2B2B) : const Color(0xFF171717),
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 13.5),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      dividerTheme: DividerThemeData(
        color: palette.borderSubtle,
        thickness: 1,
        space: 1,
      ),
    );
  }
}
