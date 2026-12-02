import 'package:flutter/material.dart';

import 'app_text.dart';
import 'exsy_palette.dart';

class AppTheme {
  AppTheme._();

  static ThemeData dark() => _build(ExsyPalette.dark);

  /// Ready for 3.0's light mode; the app turns it on once every screen
  /// reads its colours from the palette.
  static ThemeData light() => _build(ExsyPalette.light);

  static ThemeData _build(ExsyPalette p) {
    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: p.line2),
    );
    final base = ThemeData(
      brightness: p.brightness,
      fontFamily: AppText.sans,
      scaffoldBackgroundColor: p.bg,
      colorScheme: ColorScheme(
        brightness: p.brightness,
        primary: p.highlight,
        onPrimary: p.isDark ? ExsyPalette.ink : Colors.white,
        secondary: ExsyPalette.leaf,
        onSecondary: Colors.white,
        surface: p.surface,
        onSurface: p.text,
        error: ExsyPalette.alert,
        onError: Colors.white,
        outline: p.line2,
      ),
      splashFactory: NoSplash.splashFactory,
      highlightColor: p.text.withValues(alpha: 0.04),
      extensions: [p],
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(
        fontFamily: AppText.sans,
        bodyColor: p.text,
        displayColor: p.text,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.isDark ? ExsyPalette.dock : p.surface2,
        isDense: true,
        hintStyle: TextStyle(color: p.muted, fontSize: 14),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: p.highlight),
        ),
        errorBorder: inputBorder.copyWith(
          borderSide: const BorderSide(color: ExsyPalette.alert),
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: p.highlight,
        selectionColor: p.highlight.withValues(alpha: 0.3),
        selectionHandleColor: p.highlight,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: p.highlight),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        modalBarrierColor: Color(0x8C043218),
      ),
    );
  }
}
