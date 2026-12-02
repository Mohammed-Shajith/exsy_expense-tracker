import 'package:flutter/material.dart';

import '../theme/exsy_palette.dart';
import 'ambient.dart';

/// A coloured card (the prototype's `.mesh`): a deep base colour with three
/// soft blobs drifting slowly over it, under ribbed glass. The spending
/// card, insight cards, account cards and the profile card are all made
/// this way - there are no flat colour fills in 3.0.
///
/// What's written on it should use [MeshColors.onCard]; [MeshCard.textOn]
/// gives the default text style for that.
/// Where a coloured card's blobs sit: as shares of a card's size, or the
/// spending card's fixed, bigger and slower ones.
enum MeshLayout { card, hero }

class MeshCard extends StatefulWidget {
  const MeshCard({
    super.key,
    required this.colors,
    this.layout = MeshLayout.card,
    this.radius = 30,
    this.padding = EdgeInsets.zero,
    this.ribs = true,
    this.border = true,
    this.child,
  });

  final MeshColors colors;
  final MeshLayout layout;
  final double radius;
  final EdgeInsetsGeometry padding;
  final bool ribs;
  final bool border;
  final Widget? child;

  /// Text on a coloured card: its own colour, with a soft shadow on dark
  /// cards so it stays readable where a light blob drifts under it.
  static TextStyle textOn(MeshColors colors) => TextStyle(
    color: colors.onCard,
    shadows: colors.lightCard
        ? null
        : const [
            Shadow(
              color: Color(0x38000000),
              blurRadius: 14,
              offset: Offset(0, 1),
            ),
          ],
  );

  @override
  State<MeshCard> createState() => _MeshCardState();
}

class _MeshCardState extends State<MeshCard> with AmbientMotion {
  // Cards start at different points of the drift, so they don't move in step.
  late final double _phase = (identityHashCode(this) % 997) / 10.0;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(widget.radius);
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: radius,
        border: widget.border
            ? Border.all(color: const Color(0x29FFFFFF))
            : null,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: MeshPainter(
                    colors: widget.colors,
                    layout: widget.layout,
                    ribs: widget.ribs,
                    phase: _phase,
                    clock: moving ? AmbientClock.instance : null,
                  ),
                ),
              ),
            ),
            Padding(
              padding: widget.padding,
              child: DefaultTextStyle.merge(
                style: MeshCard.textOn(widget.colors),
                child: widget.child ?? const SizedBox(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Paints a [MeshCard]'s colour: base, three drifting blobs, then ribs.
/// The blobs' sizes, places and drift follow the prototype's CSS (each a
/// circle a share of the card's width, blurred 26px, moving back and forth
/// over 13-18 s).
class MeshPainter extends CustomPainter {
  MeshPainter({
    required this.colors,
    this.layout = MeshLayout.card,
    this.ribs = true,
    this.phase = 0,
    this.clock,
  }) : super(repaint: clock);

  final MeshColors colors;
  final MeshLayout layout;
  final bool ribs;
  final double phase;
  final AmbientClock? clock;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.drawRect(Offset.zero & size, Paint()..color = colors.base);

    final s = (clock?.seconds ?? 0) + phase;
    final o = colors.opacities;
    // Diameter, top-left, drift (dx, dy, scale), period and opacity of
    // each blob.
    final hero = layout == MeshLayout.hero;
    final blur = hero ? 34.0 : 26.0;
    final blobs = hero
        ? [
            (
              270.0,
              const Offset(-70, -50),
              const (80.0, 40.0, 0.15),
              16.0,
              o[0],
            ),
            (
              230.0,
              Offset(w + 60 - 230, 0),
              const (-70.0, 34.0, -0.12),
              19.0,
              o[1],
            ),
            (
              170.0,
              Offset(120, h + 80 - 170),
              const (-90.0, -36.0, 0.2),
              14.0,
              o[2],
            ),
          ]
        : [
            (
              0.88 * w,
              Offset(-0.24 * w, -0.58 * h),
              const (80.0, 40.0, 0.15),
              15.0,
              o[0],
            ),
            (
              0.72 * w,
              Offset(1.26 * w - 0.72 * w, 1.62 * h - 0.72 * w),
              const (-70.0, 34.0, -0.12),
              18.0,
              o[1],
            ),
            (
              0.46 * w,
              Offset(0.30 * w, 1.34 * h - 0.46 * w),
              const (-90.0, -36.0, 0.2),
              13.0,
              o[2],
            ),
          ];
    for (final (i, (diameter, topLeft, drift, period, opacity))
        in blobs.indexed) {
      final t = alternate(s, period);
      final r = diameter / 2 * (1 + drift.$3 * t);
      final centre =
          topLeft +
          Offset(diameter / 2 + drift.$1 * t, diameter / 2 + drift.$2 * t);
      final colour = colors.blobs[i].withValues(alpha: opacity);
      final outer = r + blur;
      canvas.drawCircle(
        centre,
        outer,
        Paint()
          ..blendMode = colors.screenBlend
              ? BlendMode.screen
              : BlendMode.srcOver
          ..shader = RadialGradient(
            colors: [colour, colour, colour.withValues(alpha: 0)],
            stops: [0, ((r - blur) / outer).clamp(0.0, 1.0), 1],
          ).createShader(Rect.fromCircle(center: centre, radius: outer)),
      );
    }

    if (ribs) {
      // Ribbed glass: every 9px, a 1px light line and a 2px dark one.
      final light = Paint()
        ..blendMode = BlendMode.overlay
        ..color = Color.fromRGBO(255, 255, 255, 0.16 * colors.ribsOpacity);
      final dark = Paint()
        ..blendMode = BlendMode.overlay
        ..color = Color.fromRGBO(0, 0, 0, 0.16 * colors.ribsOpacity);
      for (var x = 0.0; x < w; x += 9) {
        canvas.drawRect(Rect.fromLTWH(x, 0, 1, h), light);
        canvas.drawRect(Rect.fromLTWH(x + 6, 0, 2, h), dark);
      }
    }
  }

  @override
  bool shouldRepaint(MeshPainter old) =>
      old.colors != colors ||
      old.layout != layout ||
      old.ribs != ribs ||
      old.clock != clock;
}
