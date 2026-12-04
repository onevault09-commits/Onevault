import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Semantic colour slots for OneVault, exposed as a [ThemeExtension].
@immutable
class OvColors extends ThemeExtension<OvColors> {
  const OvColors({
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.accentText,
    required this.inverse,
    required this.onInverse,
  });

  final Color background;
  final Color surface;
  final Color surfaceAlt;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;

  /// Red for fills, dots and icons.
  final Color accent;

  /// Red that keeps >= 4.5:1 contrast as small text on [background].
  final Color accentText;

  /// High-emphasis selected fill (white in dark mode, ink in light mode).
  final Color inverse;
  final Color onInverse;

  static const dark = OvColors(
    background: OvPrimitives.black,
    surface: OvPrimitives.graphite,
    surfaceAlt: OvPrimitives.graphite2,
    border: OvPrimitives.graphiteBorder,
    textPrimary: OvPrimitives.white,
    textSecondary: OvPrimitives.grey160,
    textMuted: OvPrimitives.grey138,
    accent: OvPrimitives.red,
    accentText: OvPrimitives.redOnDark,
    inverse: OvPrimitives.white,
    onInverse: OvPrimitives.black,
  );

  static const light = OvColors(
    background: OvPrimitives.paper,
    surface: OvPrimitives.paperSurface,
    surfaceAlt: OvPrimitives.paper2,
    border: OvPrimitives.paperBorder,
    textPrimary: OvPrimitives.ink,
    textSecondary: OvPrimitives.ink2,
    textMuted: OvPrimitives.ink3,
    accent: OvPrimitives.red,
    accentText: OvPrimitives.red,
    inverse: OvPrimitives.ink,
    onInverse: OvPrimitives.white,
  );

  static OvColors of(BuildContext context) {
    final c = Theme.of(context).extension<OvColors>();
    assert(c != null, 'OvColors missing from ThemeData');
    return c ?? dark;
  }

  @override
  OvColors copyWith({Color? background}) => this;

  @override
  OvColors lerp(ThemeExtension<OvColors>? other, double t) {
    if (other is! OvColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return OvColors(
      background: l(background, other.background),
      surface: l(surface, other.surface),
      surfaceAlt: l(surfaceAlt, other.surfaceAlt),
      border: l(border, other.border),
      textPrimary: l(textPrimary, other.textPrimary),
      textSecondary: l(textSecondary, other.textSecondary),
      textMuted: l(textMuted, other.textMuted),
      accent: l(accent, other.accent),
      accentText: l(accentText, other.accentText),
      inverse: l(inverse, other.inverse),
      onInverse: l(onInverse, other.onInverse),
    );
  }
}

/// Text styles. Dot-matrix type is reserved for the wordmark and large
/// figures; mono for amounts, dates and technical labels; Inter elsewhere.
abstract final class OvType {
  static const _dotVariations = [
    FontVariation('wght', 700),
    FontVariation('ROND', 100),
  ];

  static TextStyle wordmark(Color c, {double size = 34}) => TextStyle(
    fontFamily: OvFonts.dot,
    fontSize: size,
    height: 1.0,
    letterSpacing: size * 0.04,
    fontVariations: _dotVariations,
    color: c,
  );

  static TextStyle displayFigure(Color c, {double size = 44}) => TextStyle(
    fontFamily: OvFonts.dot,
    fontSize: size,
    height: 1.05,
    letterSpacing: 0.5,
    fontVariations: _dotVariations,
    fontFeatures: const [FontFeature.tabularFigures()],
    color: c,
  );

  /// Spaced, uppercase technical label (e.g. "MONTHLY SPEND").
  static TextStyle label(Color c, {double size = 12}) => TextStyle(
    fontFamily: OvFonts.mono,
    fontSize: size,
    letterSpacing: size * 0.28,
    fontWeight: FontWeight.w500,
    height: 1.3,
    color: c,
  );

  static TextStyle mono(
    Color c, {
    double size = 14,
    FontWeight weight = FontWeight.w400,
  }) => TextStyle(
    fontFamily: OvFonts.mono,
    fontSize: size,
    fontWeight: weight,
    height: 1.35,
    fontFeatures: const [FontFeature.tabularFigures()],
    color: c,
  );
}

ThemeData buildOvTheme(Brightness brightness) {
  final c = brightness == Brightness.dark ? OvColors.dark : OvColors.light;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.inverse,
    onPrimary: c.onInverse,
    secondary: c.textSecondary,
    onSecondary: c.background,
    error: c.accent,
    onError: OvPrimitives.white,
    surface: c.background,
    onSurface: c.textPrimary,
    surfaceContainerLowest: c.background,
    surfaceContainerLow: c.surface,
    surfaceContainer: c.surface,
    surfaceContainerHigh: c.surfaceAlt,
    surfaceContainerHighest: c.surfaceAlt,
    onSurfaceVariant: c.textSecondary,
    outline: c.border,
    outlineVariant: c.border,
    tertiary: c.accent,
    onTertiary: OvPrimitives.white,
  );

  TextStyle inter(double size, FontWeight w, {double height = 1.35}) =>
      TextStyle(
        fontFamily: OvFonts.ui,
        fontSize: size,
        fontWeight: w,
        height: height,
        color: c.textPrimary,
      );

  final textTheme = TextTheme(
    displayLarge: OvType.displayFigure(c.textPrimary, size: 52),
    displayMedium: OvType.displayFigure(c.textPrimary, size: 44),
    displaySmall: OvType.displayFigure(c.textPrimary, size: 34),
    headlineLarge: inter(28, FontWeight.w600, height: 1.2),
    headlineMedium: inter(24, FontWeight.w600, height: 1.2),
    headlineSmall: inter(20, FontWeight.w600, height: 1.25),
    titleLarge: inter(18, FontWeight.w600),
    titleMedium: inter(16, FontWeight.w500),
    titleSmall: inter(14, FontWeight.w500),
    bodyLarge: inter(16, FontWeight.w400, height: 1.5),
    bodyMedium: inter(14, FontWeight.w400, height: 1.5),
    bodySmall: inter(
      12.5,
      FontWeight.w400,
      height: 1.45,
    ).copyWith(color: c.textSecondary),
    labelLarge: inter(15, FontWeight.w500),
    labelMedium: OvType.mono(c.textSecondary, size: 12.5),
    labelSmall: OvType.label(c.textSecondary, size: 11),
  );

  OutlineInputBorder border(Color color, [double w = 1]) => OutlineInputBorder(
    borderRadius: OvRadius.mdAll,
    borderSide: BorderSide(color: color, width: w),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.background,
    canvasColor: c.background,
    fontFamily: OvFonts.ui,
    textTheme: textTheme,
    extensions: [c],
    splashFactory: InkRipple.splashFactory,
    dividerTheme: DividerThemeData(color: c.border, thickness: 1, space: 1),
    iconTheme: IconThemeData(color: c.textPrimary, size: 22),
    appBarTheme: AppBarTheme(
      backgroundColor: c.background,
      foregroundColor: c.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: OvType.label(c.textPrimary, size: 13),
      systemOverlayStyle: brightness == Brightness.dark
          ? SystemUiOverlayStyle.light.copyWith(
              statusBarColor: const Color(0x00000000),
              systemNavigationBarColor: c.background,
            )
          : SystemUiOverlayStyle.dark.copyWith(
              statusBarColor: const Color(0x00000000),
              systemNavigationBarColor: c.background,
            ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: OvSpace.lg,
        vertical: OvSpace.lg,
      ),
      hintStyle: inter(15, FontWeight.w400).copyWith(color: c.textMuted),
      labelStyle: inter(15, FontWeight.w400).copyWith(color: c.textSecondary),
      floatingLabelStyle: OvType.label(c.textSecondary, size: 12),
      errorStyle: inter(12.5, FontWeight.w400).copyWith(color: c.accentText),
      // Helper and error text wrap instead of being cut off (small screens,
      // large text). Material's default is a single line.
      helperMaxLines: 4,
      errorMaxLines: 4,
      hintMaxLines: 3,
      helperStyle: inter(
        12.5,
        FontWeight.w400,
      ).copyWith(color: c.textSecondary),
      border: border(c.border),
      enabledBorder: border(c.border),
      focusedBorder: border(c.textPrimary),
      errorBorder: border(c.accent),
      focusedErrorBorder: border(c.accent, 1.4),
      disabledBorder: border(c.border.withValues(alpha: 0.5)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.inverse,
        foregroundColor: c.onInverse,
        disabledBackgroundColor: c.surfaceAlt,
        disabledForegroundColor: c.textMuted,
        minimumSize: const Size.fromHeight(54),
        shape: const RoundedRectangleBorder(borderRadius: OvRadius.pillAll),
        textStyle: inter(15, FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.textPrimary,
        side: BorderSide(color: c.border),
        minimumSize: const Size.fromHeight(54),
        shape: const RoundedRectangleBorder(borderRadius: OvRadius.pillAll),
        textStyle: inter(15, FontWeight.w500),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.textPrimary,
        minimumSize: const Size(OvTouch.min, OvTouch.min),
        textStyle: inter(14, FontWeight.w500),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: c.textPrimary,
        minimumSize: const Size(OvTouch.min, OvTouch.min),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.inverse,
      contentTextStyle: inter(14, FontWeight.w500).copyWith(color: c.onInverse),
      behavior: SnackBarBehavior.floating,
      shape: const RoundedRectangleBorder(borderRadius: OvRadius.mdAll),
      actionTextColor: c.accent,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      modalBackgroundColor: c.surface,
      showDragHandle: true,
      dragHandleColor: c.border,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(OvRadius.lg)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: OvRadius.lgAll,
        side: BorderSide(color: c.border),
      ),
      titleTextStyle: inter(18, FontWeight.w600),
      contentTextStyle: inter(
        14.5,
        FontWeight.w400,
      ).copyWith(color: c.textSecondary),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.onInverse : c.textMuted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.inverse : c.surfaceAlt,
      ),
      trackOutlineColor: WidgetStateProperty.all(c.border),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.inverse : null,
      ),
      checkColor: WidgetStateProperty.all(c.onInverse),
      side: BorderSide(color: c.textMuted, width: 1.4),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.textPrimary : c.textMuted,
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: c.textPrimary,
      linearTrackColor: c.surfaceAlt,
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: c.surface,
      headerBackgroundColor: c.surface,
      headerForegroundColor: c.textPrimary,
      dayForegroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.onInverse : c.textPrimary,
      ),
      dayBackgroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.inverse : null,
      ),
      todayForegroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.onInverse : c.accentText,
      ),
      todayBorder: BorderSide(color: c.accent),
      shape: RoundedRectangleBorder(
        borderRadius: OvRadius.lgAll,
        side: BorderSide(color: c.border),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.surfaceAlt,
      shape: RoundedRectangleBorder(
        borderRadius: OvRadius.mdAll,
        side: BorderSide(color: c.border),
      ),
      textStyle: inter(14, FontWeight.w400),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: FadeForwardsPageTransitionsBuilder()},
    ),
  );
}

/// Adjustments applied app-wide when the user's font size is large.
/// Field labels stay floated above the input (where they have the full
/// width and the smaller label style) instead of resting inside a field,
/// where a single-line label would be cut off.
Widget largeTextAdjustments(BuildContext context, Widget child) {
  final large = MediaQuery.textScalerOf(context).scale(10) > 13;
  if (!large) return child;
  final theme = Theme.of(context);
  return Theme(
    data: theme.copyWith(
      inputDecorationTheme: theme.inputDecorationTheme.copyWith(
        floatingLabelBehavior: FloatingLabelBehavior.always,
      ),
    ),
    child: child,
  );
}
