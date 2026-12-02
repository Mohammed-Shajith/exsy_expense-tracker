import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/widgets/lucide_icon.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/tile.dart';
import '../../data/local/app_database.dart';
import '../../data/transactions/spending_summary.dart';
import '../transactions/category_style.dart';

/// The "At a glance" grid: spending pace and where it went side by side,
/// UPI activity across the full width below - frosted tiles over a soft
/// lime glow. Tiles come in one after another like the design's staggered
/// tile-in.
class OverviewTiles extends StatelessWidget {
  const OverviewTiles({
    super.key,
    required this.summary,
    required this.categories,
    required this.onOpenInsights,
    required this.onOpenCards,
  });

  final SpendingSummary summary;
  final Map<String, LocalCategory> categories;
  final VoidCallback onOpenInsights;
  final VoidCallback onOpenCards;

  static const _gap = 10.0;
  static const _rowHeight = 224.0;
  static const _countHeight = 132.0;

  @override
  Widget build(BuildContext context) {
    Widget staggered(int index, Widget child) => Reveal.tile(
      delay: Duration(milliseconds: 50 + 80 * index),
      child: child,
    );
    const height = _rowHeight + _gap + _countHeight;

    return LayoutBuilder(
      builder: (context, constraints) => Stack(
        clipBehavior: Clip.none,
        children: [
          // `.tile-grid:before`: diagonal bands of lime and white light,
          // blurred, spilling past the sides - what the glass shows through.
          Positioned(
            top: height * 0.11,
            bottom: height * 0.09,
            left: -constraints.maxWidth * 0.12,
            right: -constraints.maxWidth * 0.12,
            child: const IgnorePointer(
              child: RepaintBoundary(child: _GlassGlow()),
            ),
          ),
          Column(
            children: [
              SizedBox(
                height: _rowHeight,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: staggered(
                        0,
                        _PaceTile(pace: summary.pace, onTap: onOpenInsights),
                      ),
                    ),
                    const SizedBox(width: _gap),
                    Expanded(
                      child: staggered(
                        1,
                        _CategoriesTile(
                          summary: summary,
                          categories: categories,
                          onTap: onOpenInsights,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: _gap),
              staggered(
                2,
                _CountTile(count: summary.moveCount, onTap: onOpenCards),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GlassGlow extends StatelessWidget {
  const _GlassGlow();

  @override
  Widget build(BuildContext context) {
    return ImageFiltered(
      imageFilter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            // 145deg
            begin: const Alignment(-0.57, -0.82),
            end: const Alignment(0.57, 0.82),
            colors: [
              Colors.transparent,
              AppColors.primary.withValues(alpha: 0.22),
              Colors.transparent,
              AppColors.foreground.withValues(alpha: 0.14),
              Colors.transparent,
            ],
            stops: const [0.10, 0.32, 0.56, 0.78, 0.95],
          ),
        ),
      ),
    );
  }
}

/// Text pinned to the bottom of a tile (`.tile-foot`).
class _TileFoot extends StatelessWidget {
  const _TileFoot({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: children,
      ),
    );
  }
}

class _PaceTile extends StatelessWidget {
  const _PaceTile({required this.pace, required this.onTap});

  final SpendingPace pace;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tile(
      color: AppColors.surfaceHigh.withValues(alpha: 0.78),
      onTap: onTap,
      child: Stack(
        children: [
          Column(
            children: [
              const TileHead(
                label: 'SPENDING PACE',
                icon: Lucide.flame,
                iconSize: 19,
              ),
              SizedBox(
                height: 147,
                child: Center(
                  child: Reveal(
                    delay: const Duration(milliseconds: 200),
                    duration: const Duration(milliseconds: 700),
                    curve: Motion.overshoot,
                    rise: 0,
                    scale: 0.7,
                    degrees: -14,
                    child: _PaceGauge(pace: pace),
                  ),
                ),
              ),
            ],
          ),
          _TileFoot(
            children: [
              Flexible(
                child: Text(
                  pace.footer,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.quiet,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              LucideIcon(
                Lucide.arrowUpRight,
                size: 16,
                color: AppColors.primary,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PaceGauge extends StatelessWidget {
  const _PaceGauge({required this.pace});

  final SpendingPace pace;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: pace.fill),
      duration: const Duration(milliseconds: 1100),
      curve: Motion.easeOutQuint,
      builder: (context, fill, child) =>
          CustomPaint(painter: _GaugePainter(fill), child: child),
      child: SizedBox.square(
        dimension: 129,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: '${pace.percent}'),
                  TextSpan(
                    text: '%',
                    style: TextStyle(fontSize: 20, color: AppColors.primary),
                  ),
                ],
              ),
              style: const TextStyle(
                fontSize: 38,
                fontWeight: FontWeight.w700,
                letterSpacing: -1,
                height: 1,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              pace.caption,
              style: AppText.monoBold(8, color: AppColors.primary),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lime arc on a dark track - the CSS conic-gradient ring with its inner
/// disc cut at 78% of the radius.
class _GaugePainter extends CustomPainter {
  const _GaugePainter(this.fill);

  final double fill;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    final ring = radius * 0.22;
    final rect = Rect.fromCircle(center: center, radius: radius - ring / 2);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = const Color(0x18C9DB5A)
        ..maskFilter = const MaskFilter.blur(BlurStyle.outer, 11),
    );
    canvas.drawCircle(
      center,
      radius - ring / 2,
      Paint()
        ..color = const Color(0xFF484D40)
        ..style = PaintingStyle.stroke
        ..strokeWidth = ring,
    );
    if (fill > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * fill,
        false,
        Paint()
          ..color = AppColors.primary
          ..style = PaintingStyle.stroke
          ..strokeWidth = ring,
      );
    }
  }

  @override
  bool shouldRepaint(_GaugePainter old) => old.fill != fill;
}

/// Bars rising from the baseline one after another (`bar-grow`), lime
/// fading to olive; every third is dimmed and the last one - now - glows.
class GrowingBars extends StatefulWidget {
  const GrowingBars({
    super.key,
    required this.values,
    this.gap = 4,
    this.dimEveryThird = true,
    this.selected,
  });

  /// Each bar's height as a fraction of the tallest possible.
  final List<double> values;
  final double gap;

  /// The design's rhythm for dense day bars; off where each bar is a
  /// meaningful unit, like a month.
  final bool dimEveryThird;

  /// The bar picked out (Insights' month by month); others dim. Without
  /// one, the last bar - now - stands out.
  final int? selected;

  @override
  State<GrowingBars> createState() => _GrowingBarsState();
}

class _GrowingBarsState extends State<GrowingBars>
    with SingleTickerProviderStateMixin {
  static const _start = 150;
  static const _stagger = 40;
  static const _grow = 550;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: Duration(
      milliseconds: _start + _stagger * (widget.values.length - 1) + _grow,
    ),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (_controller.isDismissed) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = _controller.duration!.inMilliseconds;
    final count = widget.values.length;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < count; i++) ...[
            if (i > 0) SizedBox(width: widget.gap),
            Expanded(
              child: _Bar(
                // Empty days keep a sliver of bar so the chart keeps its rhythm.
                height: math.max(widget.values[i], 0.05),
                grown: Interval(
                  (_start + _stagger * i) / total,
                  (_start + _stagger * i + _grow) / total,
                  curve: Motion.easeOutQuint,
                ).transform(_controller.value),
                opacity: widget.selected != null
                    ? (i == widget.selected ? 1 : 0.4)
                    : i == count - 1
                    ? 1
                    : (widget.dimEveryThird && (i + 1) % 3 == 0 ? 0.38 : 0.8),
                glow: i == (widget.selected ?? count - 1),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.height,
    required this.grown,
    required this.opacity,
    required this.glow,
  });

  final double height;
  final double grown;
  final double opacity;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    return FractionallySizedBox(
      heightFactor: (height * grown).clamp(0.0, 1.0),
      alignment: Alignment.bottomCenter,
      child: Opacity(
        opacity: opacity,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [AppColors.primary, Color(0xFF506B13)],
            ),
            boxShadow: glow
                ? const [BoxShadow(color: Color(0x55C9DB5A), blurRadius: 10)]
                : null,
          ),
        ),
      ),
    );
  }
}

class _CategoriesTile extends StatelessWidget {
  const _CategoriesTile({
    required this.summary,
    required this.categories,
    required this.onTap,
  });

  final SpendingSummary summary;
  final Map<String, LocalCategory> categories;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final total = summary.spentPaise;
    final shares = summary.byCategory;

    return Tile(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const TileHead(label: 'WHERE IT WENT', icon: Lucide.wallet),
          const SizedBox(height: 24),
          ShareTrack(
            fractions: [
              for (final s in shares) total == 0 ? 0 : s.paise / total,
            ],
          ),
          const SizedBox(height: 20),
          if (shares.isEmpty)
            Text(
              'Nothing spent yet',
              style: TextStyle(color: AppColors.quiet, fontSize: 10),
            )
          else
            for (final (rank, share) in shares.take(3).indexed) ...[
              if (rank > 0) const SizedBox(height: 9),
              Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: CategoryStyle.shareColor(rank),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      share.categoryId == null
                          ? CategoryStyle.uncategorized.label
                          : CategoryStyle.of(categories[share.categoryId])
                                .label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: AppColors.quiet, fontSize: 10),
                    ),
                  ),
                  Text(
                    '${(share.paise / total * 100).round()}%',
                    style: AppText.monoBold(10, color: AppColors.foreground),
                  ),
                ],
              ),
            ],
        ],
      ),
    );
  }
}

/// The segmented "where it went" bar: one segment per category, widest
/// first, sliding out from the left.
class ShareTrack extends StatelessWidget {
  const ShareTrack({super.key, required this.fractions});

  final List<double> fractions;

  static const _gap = 3.0;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 13,
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: AppColors.line,
        borderRadius: BorderRadius.circular(4),
      ),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 500),
        curve: Motion.easeOutQuint,
        builder: (context, grown, _) => LayoutBuilder(
          builder: (context, constraints) {
            final room =
                constraints.maxWidth - _gap * math.max(fractions.length - 1, 0);
            return Row(
              children: [
                for (final (rank, fraction) in fractions.indexed) ...[
                  if (rank > 0) const SizedBox(width: _gap),
                  Container(
                    width: math.max(fraction * room, 2) * grown,
                    color: CategoryStyle.shareColor(rank),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CountTile extends StatelessWidget {
  const _CountTile({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // The caption and dots sit at fixed spots from the tile's edge, so allow
    // for whichever padding the tile has.
    final inset = isCompactWidth(context) ? 11.0 : 15.0;
    return Tile(
      height: 132,
      color: AppColors.surfaceHigh.withValues(alpha: 0.75),
      onTap: onTap,
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const TileHead(label: 'UPI ACTIVITY', icon: Lucide.creditCard),
              const SizedBox(height: 8),
              _CountPop(text: count.toString().padLeft(2, '0')),
            ],
          ),
          // Beside the number rather than under it.
          Positioned(
            left: 91 - inset,
            bottom: 32 - inset,
            child: Text(
              count == 1 ? 'move this month' : 'moves this month',
              style: TextStyle(color: AppColors.quiet, fontSize: 10),
            ),
          ),
          Positioned(
            right: 0,
            bottom: 29 - inset,
            child: Row(
              children: [
                for (var i = 0; i < 5; i++) ...[
                  if (i > 0) const SizedBox(width: 5),
                  Opacity(
                    opacity: i.isOdd ? 0.4 : 1,
                    child: PulseDot(
                      size: 6,
                      radius: 2,
                      period: const Duration(milliseconds: 2400),
                      delay: Duration(milliseconds: 300 * i),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The big activity count, dropping in while its letters pull together
/// (`count-pop`).
class _CountPop extends StatefulWidget {
  const _CountPop({required this.text});

  final String text;

  @override
  State<_CountPop> createState() => _CountPopState();
}

class _CountPopState extends State<_CountPop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 550),
  );
  Timer? _delay;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (_controller.isDismissed && _delay == null) {
      _delay = Timer(const Duration(milliseconds: 250), () {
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
      builder: (context, _) {
        final t = Motion.easeOutQuint.transform(_controller.value);
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, 12 * (1 - t)),
            child: Text(
              widget.text,
              style: TextStyle(
                color: AppColors.primary,
                fontSize: 53,
                fontWeight: FontWeight.w700,
                height: 0.96,
                letterSpacing: 2 - 5 * t,
              ),
            ),
          ),
        );
      },
    );
  }
}
