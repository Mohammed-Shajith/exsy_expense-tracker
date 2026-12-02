import 'package:flutter/widgets.dart';

import '../theme/exsy_palette.dart';

/// Keeps the clock and battery readable once a page scrolls under them: the
/// page colour, fading out just below the status bar. Goes last in a
/// full-screen [Stack].
class StatusBarScrim extends StatelessWidget {
  const StatusBarScrim({super.key});

  @override
  Widget build(BuildContext context) {
    final bg = context.palette.bg;
    final top = MediaQuery.paddingOf(context).top;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      height: top + 14,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [bg, bg, bg.withValues(alpha: 0)],
              stops: [0, top / (top + 14), 1],
            ),
          ),
        ),
      ),
    );
  }
}

/// The page colour rising behind the bottom bar, so rows slide away under
/// it instead of showing between the bar and the screen's edge.
class BottomFade extends StatelessWidget {
  const BottomFade({super.key});

  @override
  Widget build(BuildContext context) {
    final bg = context.palette.bg;
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      height: 120 + MediaQuery.paddingOf(context).bottom,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [bg.withValues(alpha: 0), bg],
              stops: const [0, 0.72],
            ),
          ),
        ),
      ),
    );
  }
}
