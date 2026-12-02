import 'package:flutter/material.dart';

import 'exsy_palette.dart';

/// The colour names screens drew with before 3.0, now following the mode on
/// screen (dark or light) through [ExsyPalette.current]. New code asks
/// `context.palette` instead.
class AppColors {
  AppColors._();

  static ExsyPalette get _p => ExsyPalette.current;

  static Color get background => _p.bg;
  static Color get foreground => _p.text;

  /// The highlight: yellow-green in dark, deep green in light.
  static Color get primary => _p.highlight;

  /// What's written on a [primary] surface.
  static Color get onPrimary => _p.isDark ? ExsyPalette.ink : Colors.white;
  static Color get onPrimaryLabel =>
      _p.isDark ? const Color(0xFF2A4A12) : Colors.white70;
  static Color get mutedForeground => _p.muted;
  static Color get quiet => _p.quiet;
  static Color get surface => _p.surface;
  static Color get surfaceHigh => _p.surface2;
  static Color get line => _p.line2;
  static Color get softLime => ExsyPalette.leafLight;
  static Color get limeDim => ExsyPalette.leaf;
  static Color get navBar => _p.bg;

  static Color get glassSurface => _p.surface2.withValues(alpha: 0.78);
  static Color get glassBorder => _p.line2;
  static Color get glassGlint => _p.text.withValues(alpha: 0.08);
  static Color get sheet => _p.surface;
  static Color get sheetEdge => ExsyPalette.leaf;
  static Color get input => _p.isDark ? ExsyPalette.dock : _p.surface2;

  /// Something went wrong - the only non-green colour in the app.
  static const alert = ExsyPalette.alert;
}
