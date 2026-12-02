import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// The Lovable design's CSS timing functions.
class Motion {
  Motion._();

  static const easeOutQuint = Cubic(0.22, 1, 0.36, 1);
  static const overshoot = Cubic(0.34, 1.4, 0.64, 1);
  static const pop = Cubic(0.34, 1.56, 0.64, 1);
}

/// A one-off entrance, played when the widget first builds - the design's
/// fade-up / tile-in / gauge-in / mark-pop keyframes with their timings.
/// Skipped when the system asks for reduced motion, like the CSS does.
/// Marks a page that fades in as a whole (the main tabs): [Reveal]s inside
/// it stay still, so a page arrives once, not twice.
class PageFades extends InheritedWidget {
  const PageFades({super.key, required super.child});

  static bool of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<PageFades>() != null;

  @override
  bool updateShouldNotify(PageFades old) => false;
}

class Reveal extends StatefulWidget {
  const Reveal({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 450),
    this.curve = Curves.easeOut,
    this.rise = 10,
    this.scale = 1,
    this.degrees = 0,
  });

  /// `fade-up`: rises 10px while fading in.
  const Reveal.fadeUp({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 450),
  }) : curve = Curves.easeOut,
       rise = 10,
       scale = 1,
       degrees = 0;

  /// `tile-in`: rises 16px from 97% scale.
  const Reveal.tile({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 500),
    this.curve = Motion.easeOutQuint,
  }) : rise = 16,
       scale = 0.97,
       degrees = 0;

  final Widget child;
  final Duration delay;
  final Duration duration;
  final Curve curve;
  final double rise;
  final double scale;
  final double degrees;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  Timer? _delay;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller.isAnimating ||
        _controller.isCompleted ||
        (_delay?.isActive ?? false))
      return;
    if (MediaQuery.disableAnimationsOf(context) || PageFades.of(context)) {
      _controller.value = 1;
    } else if (widget.delay == Duration.zero) {
      _controller.forward();
    } else {
      _delay = Timer(widget.delay, () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        if (_controller.isCompleted) return child!;
        final t = widget.curve.transform(_controller.value);
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, widget.rise * (1 - t)),
            child: Transform.rotate(
              angle: widget.degrees * (1 - t) * math.pi / 180,
              child: Transform.scale(
                scale: widget.scale + (1 - widget.scale) * t,
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The breathing halo on the live dots (`pulse-dot`): a ring that swells
/// out to [spread] while fading, then back.
class PulseDot extends StatefulWidget {
  const PulseDot({
    super.key,
    this.size = 5,
    this.color,
    this.radius,
    this.period = const Duration(seconds: 2),
    this.delay = Duration.zero,
    this.spread = 5,
  });

  final double size;
  final Color? color;

  /// Corner radius; a circle when null.
  final double? radius;
  final Duration period;
  final Duration delay;
  final double spread;

  @override
  State<PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<PulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.period,
  );
  Timer? _delay;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _delay?.cancel();
      _controller.stop();
      return;
    }
    if (_controller.isAnimating || (_delay?.isActive ?? false)) return;
    _delay = Timer(widget.delay, () {
      if (mounted) _controller.repeat();
    });
  }

  @override
  void dispose() {
    _delay?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shape = widget.radius == null
        ? const CircleBorder()
        : RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(widget.radius!),
          );
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final v = _controller.value;
        final swell = Curves.easeInOut.transform(v < 0.5 ? v * 2 : 2 - v * 2);
        return Container(
          width: widget.size,
          height: widget.size,
          decoration: ShapeDecoration(
            color: widget.color ?? AppColors.primary,
            shape: shape,
            shadows: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.4 * (1 - swell)),
                spreadRadius: widget.spread * swell,
              ),
            ],
          ),
        );
      },
    );
  }
}
