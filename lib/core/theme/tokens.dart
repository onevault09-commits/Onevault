import 'package:material_ui/material_ui.dart';

/// Raw palette primitives. Only `lib/core/theme` should reference these
/// directly; widgets read semantic colours through [OvColors].
abstract final class OvPrimitives {
  static const black = Color(0xFF0A0A0A);
  static const graphite = Color(0xFF141414);
  static const graphite2 = Color(0xFF1C1C1C);
  static const graphiteBorder = Color(0xFF303030);
  static const white = Color(0xFFFFFFFF);
  static const grey160 = Color(0xFFA0A0A0);
  static const grey138 = Color(0xFF8A8A8A);
  static const red = Color(0xFFD71920);

  /// Lighter red used for *small* text on dark surfaces: #D71920 on #0A0A0A
  /// is ~3.8:1, below WCAG AA for body text, so small red text uses this.
  static const redOnDark = Color(0xFFFF5C61);

  static const paper = Color(0xFFF5F5F5);
  static const paperSurface = Color(0xFFFFFFFF);
  static const paper2 = Color(0xFFEBEBEB);
  static const paperBorder = Color(0xFFD8D8D8);
  static const ink = Color(0xFF111111);
  static const ink2 = Color(0xFF666666);
  static const ink3 = Color(0xFF6B6B6B);
}

/// Spacing scale (logical pixels).
abstract final class OvSpace {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
  static const double huge = 48;

  /// Horizontal page gutter.
  static const double gutter = 20;
}

/// Corner radii: restrained, never bubbly.
abstract final class OvRadius {
  static const double sm = 8;
  static const double md = 14;
  static const double lg = 20;
  static const double pill = 999;

  static const BorderRadius smAll = BorderRadius.all(Radius.circular(sm));
  static const BorderRadius mdAll = BorderRadius.all(Radius.circular(md));
  static const BorderRadius lgAll = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius pillAll = BorderRadius.all(Radius.circular(pill));
}

/// Motion tokens. Collapsed to zero when the platform requests reduced motion.
abstract final class OvMotion {
  static const Duration fast = Duration(milliseconds: 140);
  static const Duration medium = Duration(milliseconds: 240);
  static const Duration slow = Duration(milliseconds: 420);
  static const Curve standard = Curves.easeOutCubic;

  static Duration of(BuildContext context, Duration d) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false ? Duration.zero : d;
}

/// Minimum interactive size.
abstract final class OvTouch {
  static const double min = 48;
}

/// Bundled font families (all SIL Open Font License, see assets/fonts).
abstract final class OvFonts {
  static const ui = 'Inter';
  static const mono = 'JetBrainsMono';
  static const dot = 'Doto';
}
