import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/app_providers.dart';

import '../theme/app_text.dart';
import '../theme/exsy_palette.dart';
import 'ambient.dart';
import 'lucide_icon.dart';

/// A frosted strip on a coloured card (Day 4 of 30's stats, an account's
/// "Spent in Nov"): what's behind it blurred, under a dark green tint and a
/// faint light edge.
class FrostedPanel extends StatelessWidget {
  const FrostedPanel({
    super.key,
    required this.child,
    this.radius = 22,
    this.padding = const EdgeInsets.fromLTRB(16, 10, 10, 10),
    this.blur = 14,
    this.tint = const Color(0x4D0D2410),
    this.edge = const Color(0x33FFFFFF),
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final double blur;
  final Color tint;
  final Color? edge;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    return ClipRRect(
      borderRadius: shape,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur / 2, sigmaY: blur / 2),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tint,
            borderRadius: shape,
            border: edge == null ? null : Border.all(color: edge!),
          ),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Text in the moving gold shine - the name in "Good evening, Shajith.".
/// Still when the phone asks for no animations.
class GoldShineText extends StatefulWidget {
  const GoldShineText(this.text, {super.key, this.style});

  final String text;
  final TextStyle? style;

  @override
  State<GoldShineText> createState() => _GoldShineTextState();
}

class _GoldShineTextState extends State<GoldShineText> with AmbientMotion {
  @override
  Widget build(BuildContext context) {
    final gold = context.palette.gold;
    final text = Text(widget.text, style: widget.style);
    if (!moving) return _shine(gold, 0, text);
    return ListenableBuilder(
      listenable: AmbientClock.instance,
      builder: (context, child) =>
          _shine(gold, (AmbientClock.instance.seconds / 6) % 1, child!),
      child: text,
    );
  }

  /// The gradient is twice the text's width and slides across it once
  /// every six seconds, wrapping round (`background-size: 200%`).
  Widget _shine(List<Color> gold, double t, Widget child) {
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) {
        final width = bounds.width * 2;
        return LinearGradient(
          colors: [...gold, gold.first],
          stops: const [0, 0.3, 0.58, 0.85, 1],
          tileMode: TileMode.repeated,
          transform: _Slide(-width * t),
        ).createShader(Rect.fromLTWH(0, 0, width, bounds.height));
      },
      child: child,
    );
  }
}

class _Slide extends GradientTransform {
  const _Slide(this.dx);

  final double dx;

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(dx, 0, 0);
}

/// The small glowing dot that says something is live ("Tracking"), with a
/// ring pulsing out of it every 2.4 s. A grey dot when [on] is false.
class LiveDot extends StatefulWidget {
  const LiveDot({super.key, this.size = 7, this.on = true});

  final double size;
  final bool on;

  @override
  State<LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<LiveDot> with AmbientMotion {
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox.square(
      dimension: widget.size,
      child: CustomPaint(
        painter: _LiveDotPainter(
          colors: widget.on
              ? [p.gold[0], p.gold[1], p.gold[2]]
              : [p.muted, p.muted, p.muted],
          clock: widget.on && moving ? AmbientClock.instance : null,
        ),
      ),
    );
  }
}

class _LiveDotPainter extends CustomPainter {
  _LiveDotPainter({required this.colors, this.clock}) : super(repaint: clock);

  final List<Color> colors;
  final AmbientClock? clock;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final r = size.width / 2;
    final clock = this.clock;
    if (clock != null) {
      // 0-70% of the cycle: a ring grows to 8px and fades; then rests.
      final t = (clock.seconds % 2.4) / 2.4;
      if (t < 0.7) {
        final k = t / 0.7;
        canvas.drawCircle(
          centre,
          r + 8 * k,
          Paint()
            ..color = const Color(0xFFC9DB5A).withValues(alpha: 0.55 * (1 - k)),
        );
      }
    }
    canvas.drawCircle(
      centre,
      r,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ).createShader(Rect.fromCircle(center: centre, radius: r)),
    );
  }

  @override
  bool shouldRepaint(_LiveDotPainter old) =>
      old.clock != clock || old.colors != colors;
}

/// A round 40px button in the header (bell, theme, share, add).
class RoundIconButton extends StatelessWidget {
  const RoundIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.badge = false,
    this.size = 40,
  });

  final Lucide icon;
  final String label;
  final VoidCallback? onPressed;
  final bool badge;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: p.surface,
            shape: BoxShape.circle,
            border: Border.all(color: p.line),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              LucideIcon(icon, size: 18, color: p.text),
              if (badge)
                Positioned(
                  top: 9,
                  right: 10,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [ExsyPalette.leafLight, ExsyPalette.leafDeep],
                      ),
                      border: Border.all(color: p.surface, width: 2),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A status pill in the header: a live dot and a short uppercase word
/// ("TRACKING").
class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.label,
    this.on = true,
    this.onTap,
  });

  final String label;
  final bool on;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: onTap != null,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: p.line),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              LiveDot(on: on),
              const SizedBox(width: 7),
              Text(
                label.toUpperCase(),
                style: TextStyle(
                  fontFamily: AppText.sans,
                  fontSize: 10.5,
                  height: 1,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.05,
                  color: on ? p.quiet : p.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// exsy's on/off switch: a pill whose white knob slides right, the track
/// turning to a leaf-green gradient (the gold shine in dark mode).
class ExsySwitch extends StatelessWidget {
  const ExsySwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final on = p.isDark
        ? p.gold
        : const [ExsyPalette.leafDeep, ExsyPalette.leafLight];
    return Semantics(
      toggled: value,
      label: label,
      enabled: onChanged != null,
      child: GestureDetector(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          width: 46,
          height: 28,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            color: value ? null : p.surface3,
            gradient: value ? LinearGradient(colors: on) : null,
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 300),
            curve: const Cubic(0.2, 0.8, 0.2, 1),
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 22,
              height: 22,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Color(0x4D000000),
                    blurRadius: 6,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The page behind every main screen: the background colour with a soft
/// green glow at the top left and a faint yellow one on the right.
class PageBackdrop extends StatelessWidget {
  const PageBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return CustomPaint(
      painter: _BackdropPainter(p.bg, p.glow, p.isDark),
      child: const SizedBox.expand(),
    );
  }
}

class _BackdropPainter extends CustomPainter {
  _BackdropPainter(this.bg, this.glow, this.dark);

  final Color bg;
  final Color glow;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = bg);
    if (!dark) return;
    void glowAt(Offset centre, double rx, double ry, Color colour) {
      canvas.save();
      canvas.translate(centre.dx, centre.dy);
      canvas.scale(1, ry / rx);
      canvas.drawCircle(
        Offset.zero,
        rx,
        Paint()
          ..shader = RadialGradient(
            colors: [colour, colour.withValues(alpha: 0)],
            stops: const [0, 0.7],
          ).createShader(Rect.fromCircle(center: Offset.zero, radius: rx)),
      );
      canvas.restore();
    }

    final w = size.width;
    final h = size.height;
    glowAt(Offset(0.08 * w, 0), 0.9 * w, 0.38 * h, glow);
    glowAt(Offset(w, 0.42 * h), 0.7 * w, 0.30 * h, const Color(0x12C9DB5A));
  }

  @override
  bool shouldRepaint(_BackdropPainter old) =>
      old.bg != bg || old.glow != glow || old.dark != dark;
}

/// A big amount with a small raised ₹ - "₹11,860" as the prototype sets it.
class Amount extends StatelessWidget {
  const Amount(
    this.rupees, {
    super.key,
    this.size = 34,
    this.color,
    this.symbolColor,
  });

  /// The formatted number without the ₹ ("11,860").
  final String rupees;
  final double size;
  final Color? color;
  final Color? symbolColor;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final base = AppText.big.copyWith(
      fontSize: size,
      letterSpacing: -size * 0.035,
      color: color ?? p.text,
    );
    // The ₹ is small and sits up at the top of the figures.
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(
            right: math.max(2, size * 0.06),
            top: size * 0.06,
          ),
          child: Text(
            '₹',
            style: base.copyWith(
              fontSize: size * 0.55,
              fontWeight: FontWeight.w500,
              letterSpacing: 0,
              color: symbolColor ?? color ?? p.quiet,
            ),
          ),
        ),
        Text(rupees, maxLines: 1, style: base),
      ],
    );
  }
}

/// The sun / moon button: switches between the dark and light look, and
/// remembers the choice.
class ThemeToggle extends ConsumerWidget {
  const ThemeToggle({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = context.palette.isDark;
    return RoundIconButton(
      icon: dark ? Lucide.sun : Lucide.moon,
      label: dark ? 'Switch to light mode' : 'Switch to dark mode',
      onPressed: () => ref
          .read(databaseProvider)
          .setSetting('theme_choice', dark ? 'light' : 'dark'),
    );
  }
}
