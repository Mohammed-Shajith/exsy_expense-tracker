import 'package:flutter/material.dart';

import 'app_colors.dart';

/// exsy 3.0's two faces: Inter for everything people read, Space Grotesk
/// for headings and numbers - at the redesign prototype's sizes.
class AppText {
  AppText._();

  static const sans = 'Inter';
  static const display = 'SpaceGrotesk';

  /// Before 3.0 small labels and numbers were set in Space Mono; they now
  /// take the display face.
  static const mono = display;

  /// "LAST 7 DAYS", "SPENT SO FAR": small uppercase Inter, tracked out.
  static TextStyle get label => TextStyle(
    fontFamily: sans,
    fontSize: 10.5,
    height: 1,
    fontWeight: FontWeight.w600,
    letterSpacing: 1.47,
    color: AppColors.mutedForeground,
  );

  /// Numbers and short figures in the display face.
  static TextStyle monoBold(double size, {Color? color}) {
    return TextStyle(
      fontFamily: display,
      fontSize: size,
      fontWeight: FontWeight.w600,
      color: color ?? AppColors.mutedForeground,
    );
  }

  /// Page titles: "Insights", "Accounts".
  static TextStyle get h1 => TextStyle(
    fontFamily: display,
    fontSize: 34,
    fontWeight: FontWeight.w600,
    letterSpacing: -1,
    height: 1.05,
    color: AppColors.foreground,
  );

  /// Section titles: "Recent activity", "By category".
  static TextStyle get h2 => TextStyle(
    fontFamily: display,
    fontSize: 22,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.44,
    height: 1.1,
    color: AppColors.foreground,
  );

  /// The greeting: "Good evening, Shajith."
  static TextStyle get greeting => TextStyle(
    fontFamily: display,
    fontSize: 32,
    fontWeight: FontWeight.w500,
    letterSpacing: -0.8,
    height: 1.08,
    color: AppColors.foreground,
  );

  /// A big amount on a card ("₹11,860"); its ₹ is set smaller and raised
  /// by [Amount].
  static TextStyle get big => TextStyle(
    fontFamily: display,
    fontSize: 34,
    fontWeight: FontWeight.w600,
    letterSpacing: -1.2,
    height: 1,
    fontFeatures: const [FontFeature.tabularFigures()],
    color: AppColors.foreground,
  );
}
