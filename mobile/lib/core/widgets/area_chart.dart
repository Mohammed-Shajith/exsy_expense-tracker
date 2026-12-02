import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:path_drawing/path_drawing.dart';

import '../theme/app_text.dart';
import '../theme/exsy_palette.dart';

/// The smooth area chart from the redesign (Home's D/W/M, Insights' month
/// by month): a glowing yellow-green line over a fading fill, a dashed
/// marker with a ringed dot and a bubble on the chosen point, and the
/// labels under it. Tap or drag to choose a point. The line draws itself
/// in when [drawn] turns true, and again when the data changes.
///
/// It runs to the card's edges: wrap it so it spans the whole card width.
class AreaChart extends StatefulWidget {
  const AreaChart({
    super.key,
    required this.labels,
    required this.values,
    required this.max,
    required this.selected,
    required this.onPick,
    required this.tipText,
    this.height = 210,
    this.dottedLast = false,
    this.drawn = true,
  });

  final List<String> labels;
  final List<double> values;
  final double max;
  final int selected;
  final ValueChanged<int> onPick;
  final String Function(int index) tipText;
  final double height;

  /// The last stretch dotted - a month still under way.
  final bool dottedLast;
  final bool drawn;

  @override
  State<AreaChart> createState() => _AreaChartState();
}

class _AreaChartState extends State<AreaChart>
    with SingleTickerProviderStateMixin {
  late final AnimationController _draw = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  static const _ease = Cubic(0.2, 0.8, 0.2, 1);

  @override
  void initState() {
    super.initState();
    // Already drawn (the page came back): just show it.
    if (widget.drawn) _draw.value = 1;
  }

  @override
  void didUpdateWidget(AreaChart old) {
    super.didUpdateWidget(old);
    final newData =
        !_same(old.values, widget.values) || !_same(old.labels, widget.labels);
    if (widget.drawn && (!old.drawn || newData)) _draw.forward(from: 0);
  }

  static bool _same<T>(List<T> a, List<T> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  void dispose() {
    _draw.dispose();
    super.dispose();
  }

  void _pick(double x, double width) {
    final g = _ChartGeometry(width, widget.height, widget.values, widget.max);
    var best = 0;
    for (var i = 1; i < g.xs.length; i++) {
      if ((g.xs[i] - x).abs() < (g.xs[best] - x).abs()) best = i;
    }
    if (best != widget.selected) widget.onPick(best);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final reduce = MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final g = _ChartGeometry(
          width,
          widget.height,
          widget.values,
          widget.max,
        );
        final point = g.points[widget.selected.clamp(0, g.points.length - 1)];
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => _pick(d.localPosition.dx, width),
          onHorizontalDragStart: (d) => _pick(d.localPosition.dx, width),
          onHorizontalDragUpdate: (d) => _pick(d.localPosition.dx, width),
          child: SizedBox(
            width: width,
            height: widget.height,
            child: TweenAnimationBuilder<Offset>(
              tween: Tween(end: point),
              duration: reduce
                  ? Duration.zero
                  : const Duration(milliseconds: 450),
              curve: _ease,
              builder: (context, marker, _) => Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: AnimatedBuilder(
                      animation: _draw,
                      builder: (context, _) => CustomPaint(
                        painter: _AreaPainter(
                          geometry: g,
                          labels: widget.labels,
                          selected: widget.selected,
                          marker: marker,
                          dottedLast: widget.dottedLast,
                          line: Curves.easeOut.transform(
                            (_draw.value / (1300 / 1600)).clamp(0.0, 1.0),
                          ),
                          area: _ease.transform(
                            ((_draw.value * 1600 - 300) / 900).clamp(0.0, 1.0),
                          ),
                          dotted: ((_draw.value * 1600 - 1100) / 500).clamp(
                            0.0,
                            1.0,
                          ),
                          palette: p,
                        ),
                      ),
                    ),
                  ),
                  _Bubble(
                    text: widget.tipText(widget.selected),
                    x: marker.dx,
                    top: _ChartGeometry.top - 8,
                    width: width,
                    palette: p,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Where everything sits: the points over their labels (inset from the
/// edges), and the line carried on to both edges of the card.
class _ChartGeometry {
  _ChartGeometry(this.width, this.height, List<double> values, double max) {
    final n = values.length;
    final bottom = this.bottom;
    xs = [
      for (var i = 0; i < n; i++)
        n == 1 ? width / 2 : label + i * (width - 2 * label) / (n - 1),
    ];
    points = [
      for (var i = 0; i < n; i++)
        Offset(
          xs[i],
          bottom -
              (max <= 0 ? 0 : (values[i] / max).clamp(0.0, 1.0)) *
                  (bottom - top),
        ),
    ];
    double clampY(double y) => y.clamp(top - 6, bottom);
    if (n >= 2) {
      final first = points[0], second = points[1];
      final last = points[n - 1], before = points[n - 2];
      lead = Offset(
        0,
        clampY(first.dy + (first.dy - second.dy) * (xs[0] / (xs[1] - xs[0]))),
      );
      tail = Offset(
        width,
        clampY(
          last.dy +
              (last.dy - before.dy) *
                  ((width - xs[n - 1]) / (xs[n - 1] - xs[n - 2])),
        ),
      );
    } else {
      lead = Offset(0, points.isEmpty ? bottom : points[0].dy);
      tail = Offset(width, points.isEmpty ? bottom : points[0].dy);
    }
  }

  static const top = 46.0;
  static const label = 22.0;

  final double width;
  final double height;
  double get bottom => height - 36;
  late final List<double> xs;
  late final List<Offset> points;
  late final Offset lead;
  late final Offset tail;

  List<Offset> get all => [lead, ...points, tail];

  /// The curve through every point (Catmull-Rom as cubic Béziers), from
  /// all[from] to all[to].
  Path curve({int from = 0, int? to}) {
    final a = all;
    final end = to ?? a.length - 1;
    final path = Path()..moveTo(a[from].dx, a[from].dy);
    for (var k = from; k < end; k++) {
      final p0 = k > 0 ? a[k - 1] : a[k];
      final p1 = a[k];
      final p2 = a[k + 1];
      final p3 = k + 2 < a.length ? a[k + 2] : p2;
      path.cubicTo(
        p1.dx + (p2.dx - p0.dx) / 6,
        p1.dy + (p2.dy - p0.dy) / 6,
        p2.dx - (p3.dx - p1.dx) / 6,
        p2.dy - (p3.dy - p1.dy) / 6,
        p2.dx,
        p2.dy,
      );
    }
    return path;
  }
}

class _AreaPainter extends CustomPainter {
  _AreaPainter({
    required this.geometry,
    required this.labels,
    required this.selected,
    required this.marker,
    required this.dottedLast,
    required this.line,
    required this.area,
    required this.dotted,
    required this.palette,
  });

  final _ChartGeometry geometry;
  final List<String> labels;
  final int selected;
  final Offset marker;
  final bool dottedLast;

  /// How far the line has drawn in, the fill faded in and the dotted
  /// stretch shown, 0-1.
  final double line;
  final double area;
  final double dotted;
  final ExsyPalette palette;

  static const _lineColours = [
    Color(0xFFF1F8BC),
    Color(0xFFC5DA48),
    Color(0xFF8FB22A),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final g = geometry;
    final w = size.width;
    final top = _ChartGeometry.top;
    final bottom = g.bottom;
    final lineShader = const LinearGradient(colors: _lineColours)
        .createShader(Rect.fromLTWH(0, 0, w, size.height));

    // Grid: three dashed lines.
    final grid = Paint()
      ..color = palette.grid
      ..strokeWidth = 1;
    for (final k in const [0.25, 0.5, 0.75]) {
      final y = bottom - k * (bottom - top);
      canvas.drawPath(
        dashPath(
          Path()
            ..moveTo(0, y)
            ..lineTo(w, y),
          dashArray: CircularIntervalList([3.0, 5.0]),
        ),
        grid,
      );
    }

    final n = g.points.length;
    final full = g.curve();
    if (area > 0) {
      final areaPath = Path.from(full)
        ..lineTo(w, bottom)
        ..lineTo(0, bottom)
        ..close();
      final bounds = Rect.fromLTWH(0, 0, w, bottom);
      canvas.saveLayer(bounds, Paint()..color = Color.fromRGBO(0, 0, 0, area));
      canvas.drawPath(areaPath, Paint()..shader = lineShader);
      canvas.drawRect(
        bounds,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x8CFFFFFF), Color(0x00FFFFFF)],
          ).createShader(bounds),
      );
      canvas.restore();
    }

    // The line: the whole curve, or all but its last stretch when that's
    // dotted; drawn in from the left.
    final solid = dottedLast && n >= 2 ? g.curve(to: n - 1) : full;
    final stroke = palette.isDark ? 3.5 : 3.0;
    final drawnPath = _partial(solid, line);
    canvas.drawPath(
      drawnPath.shift(const Offset(0, 3)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = const Color(0x598FB22A)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawPath(
      drawnPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..shader = lineShader,
    );
    if (dottedLast && n >= 2 && dotted > 0) {
      final rest = g.curve(from: n - 1);
      canvas.drawPath(
        dashPath(rest, dashArray: CircularIntervalList([2.0, 6.0])),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..shader = lineShader
          ..color = Color.fromRGBO(0, 0, 0, dotted),
      );
    }

    // Dashed marker line, then the ringed dot with its glow.
    final tick = palette.text.withValues(alpha: palette.isDark ? 0.55 : 0.45);
    canvas.drawPath(
      dashPath(
        Path()
          ..moveTo(marker.dx, top - 8)
          ..lineTo(marker.dx, bottom),
        dashArray: CircularIntervalList([3.0, 4.0]),
      ),
      Paint()
        ..color = tick
        ..strokeWidth = 1.5,
    );
    canvas.drawCircle(
      marker,
      9,
      Paint()
        ..color = const Color(0xCCC9DB4A)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawCircle(marker, 6, Paint()..color = palette.surface);
    canvas.drawCircle(
      marker,
      6,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = palette.text,
    );

    // Labels, the chosen one bold.
    for (var i = 0; i < labels.length && i < n; i++) {
      final on = i == selected;
      final tp = TextPainter(
        text: TextSpan(
          text: labels[i],
          style: TextStyle(
            fontFamily: AppText.sans,
            fontSize: 11,
            fontWeight: on ? FontWeight.w700 : FontWeight.w500,
            color: on ? palette.text : palette.muted,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final baseline = tp.computeDistanceToActualBaseline(
        TextBaseline.alphabetic,
      );
      tp.paint(
        canvas,
        Offset(g.xs[i] - tp.width / 2, size.height - 10 - baseline),
      );
    }
  }

  /// The first [t] (0-1) of [path]'s length.
  static Path _partial(Path path, double t) {
    if (t >= 1) return path;
    final out = Path();
    if (t <= 0) return out;
    for (final metric in path.computeMetrics()) {
      out.addPath(metric.extractPath(0, metric.length * t), Offset.zero);
    }
    return out;
  }

  @override
  bool shouldRepaint(_AreaPainter old) =>
      old.geometry.width != geometry.width ||
      old.marker != marker ||
      old.selected != selected ||
      old.line != line ||
      old.area != area ||
      old.dotted != dotted ||
      old.palette != palette ||
      old.labels != labels;
}

/// The value bubble: sits at the top of the marker line, centred on it,
/// kept inside the card near the edges.
class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.text,
    required this.x,
    required this.top,
    required this.width,
    required this.palette,
  });

  final String text;
  final double x;
  final double top;
  final double width;
  final ExsyPalette palette;

  static TextStyle get _style => TextStyle(
    fontFamily: AppText.display,
    fontSize: 12,
    height: 1,
    fontWeight: FontWeight.w600,
  );

  @override
  Widget build(BuildContext context) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: _style),
      textDirection: TextDirection.ltr,
    )..layout();
    final bw = tp.width + 22;
    const bh = 26.0;
    final left = math.max(8.0, math.min(width - bw - 8, x - bw / 2));
    final dark = palette.isDark;
    return Positioned(
      left: left,
      top: top - bh,
      child: Container(
        height: bh,
        padding: const EdgeInsets.symmetric(horizontal: 11),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: dark
              ? LinearGradient(
                  colors: palette.gold,
                  stops: const [0, 0.3, 0.58, 1],
                  transform: const GradientRotation(0.44),
                )
              : const LinearGradient(
                  colors: [
                    ExsyPalette.leaf,
                    ExsyPalette.leaf,
                    ExsyPalette.leafDeep,
                  ],
                  stops: [0, 0.55, 1],
                ),
          boxShadow: [
            BoxShadow(
              color: dark ? const Color(0x8CCDE04C) : const Color(0x99215817),
              blurRadius: 20,
              spreadRadius: -4,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Text(
          text,
          style: _style.copyWith(
            color: dark ? ExsyPalette.inkGold : Colors.white,
          ),
        ),
      ),
    );
  }
}
