import 'package:flutter/widgets.dart';
import 'package:path_drawing/path_drawing.dart';

/// Icons from Lucide (lucide.dev, ISC licence) - the set the Lovable design
/// uses. Drawn from their SVG source on a 24-unit grid rather than an icon
/// font, so stroke width can change per use like it does on the web (the
/// bottom nav draws its active icon heavier).
enum Lucide {
  arrowDownLeft([_Path('M17 7 7 17'), _Path('M17 17H7V7')]),
  arrowLeft([_Path('m12 19-7-7 7-7'), _Path('M19 12H5')]),
  arrowLeftRight([
    _Path('M8 3 4 7l4 4'),
    _Path('M4 7h16'),
    _Path('m16 21 4-4-4-4'),
    _Path('M20 17H4'),
  ]),
  arrowUpRight([_Path('M7 7h10v10'), _Path('M7 17 17 7')]),
  bell([
    _Path('M10.268 21a2 2 0 0 0 3.464 0'),
    _Path(
      'M3.262 15.326A1 1 0 0 0 4 17h16a1 1 0 0 0 .74-1.673C19.41 13.956 18 12.499 18 8A6 6 0 0 0 6 8'
      'c0 4.499-1.411 5.956-2.738 7.326',
    ),
  ]),
  calendarDays([
    _Path('M8 2v4'),
    _Path('M16 2v4'),
    _Rect(3, 4, 18, 18, 2),
    _Path('M3 10h18'),
    _Path('M8 14h.01'),
    _Path('M12 14h.01'),
    _Path('M16 14h.01'),
    _Path('M8 18h.01'),
    _Path('M12 18h.01'),
    _Path('M16 18h.01'),
  ]),
  car([
    _Path(
      'M19 17h2c.6 0 1-.4 1-1v-3c0-.9-.7-1.7-1.5-1.9C18.7 10.6 16 10 16 10s-1.3-1.4-2.2-2.3'
      'c-.5-.4-1.1-.7-1.8-.7H5c-.6 0-1.1.4-1.4.9l-1.4 2.9A3.7 3.7 0 0 0 2 12v4c0 .6.4 1 1 1h2',
    ),
    _Circle(7, 17, 2),
    _Path('M9 17h6'),
    _Circle(17, 17, 2),
  ]),
  check([_Path('M20 6 9 17l-5-5')]),
  chevronDown([_Path('m6 9 6 6 6-6')]),
  chevronLeft([_Path('m15 18-6-6 6-6')]),
  chevronRight([_Path('m9 18 6-6-6-6')]),
  circleHelp([
    _Circle(12, 12, 10),
    _Path('M9.09 9a3 3 0 0 1 5.83 1c0 2-3 3-3 3'),
    _Path('M12 17h.01'),
  ]),
  clapperboard([
    _Path(
      'M20.2 6 3 11l-.9-2.4c-.3-1.1.3-2.2 1.3-2.5l13.5-4c1.1-.3 2.2.3 2.5 1.3Z',
    ),
    _Path('m6.2 5.3 3.1 3.9'),
    _Path('m12.4 3.4 3.1 4'),
    _Path('M3 11h18v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2Z'),
  ]),
  cloudUpload([
    _Path('M12 13v8'),
    _Path('M4 14.899A7 7 0 1 1 15.71 8h1.79a4.5 4.5 0 0 1 2.5 8.242'),
    _Path('m8 17 4-4 4 4'),
  ]),
  creditCard([_Rect(2, 5, 20, 14, 2), _Line(2, 10, 22, 10)]),
  ellipsis([_Circle(12, 12, 1), _Circle(19, 12, 1), _Circle(5, 12, 1)]),
  fileUp([
    _Path('M15 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V7Z'),
    _Path('M14 2v4a2 2 0 0 0 2 2h4'),
    _Path('M12 12v6'),
    _Path('m15 15-3-3-3 3'),
  ]),
  flame([
    _Path(
      'M12 3q1 4 4 6.5t3 5.5a1 1 0 0 1-14 0 5 5 0 0 1 1-3 1 1 0 0 0 5 0c0-2-1.5-3-1.5-5q0-2 2.5-4',
    ),
  ]),
  heartPulse([
    _Path(
      'M19 14c1.49-1.46 3-3.21 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.76 0-3 .5-4.5 2-1.5-1.5-2.74-2-4.5-2'
      'A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4.05 3 5.5l7 7Z',
    ),
    _Path('M3.22 12H9.5l.5-1 2 4.5 2-7 1.5 3.5h5.27'),
  ]),
  history([
    _Path('M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8'),
    _Path('M3 3v5h5'),
    _Path('M12 7v5l4 2'),
  ]),
  house([
    _Path('M15 21v-8a1 1 0 0 0-1-1h-4a1 1 0 0 0-1 1v8'),
    _Path(
      'M3 10a2 2 0 0 1 .709-1.528l7-6a2 2 0 0 1 2.582 0l7 6A2 2 0 0 1 21 10v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z',
    ),
  ]),
  landmark([
    _Line(3, 22, 21, 22),
    _Line(6, 18, 6, 11),
    _Line(10, 18, 10, 11),
    _Line(14, 18, 14, 11),
    _Line(18, 18, 18, 11),
    _Path('M12 2 20 7H4z'),
  ]),
  layers([
    _Path('M12 2 2 7l10 5 10-5z'),
    _Path('m2 17 10 5 10-5'),
    _Path('m2 12 10 5 10-5'),
  ]),
  logOut([
    _Path('m16 17 5-5-5-5'),
    _Path('M21 12H9'),
    _Path('M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4'),
  ]),
  messageSquare([
    _Path('M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z'),
  ]),
  moon([_Path('M12 3a2 2 3 3 3 0 0 0 0 3 7 7-9-9Z')]),
  notepadText([
    _Path('M8 2v4'),
    _Path('M12 2v4'),
    _Path('M16 2v4'),
    _Rect(4, 4, 16, 18, 2),
    _Path('M8 10h6'),
    _Path('M8 14h8'),
    _Path('M8 18h5'),
  ]),
  pencil([
    _Path('M17 3a2.85 2.83 0 1 1 4 4L7.5 20.5 2 22l1.5-5.5Z'),
    _Path('m15 5 4 4'),
  ]),
  plus([_Path('M5 12h14'), _Path('M12 5v14')]),
  receiptText([
    _Path('M13 16H8'),
    _Path('M14 8H8'),
    _Path('M16 12H8'),
    _Path(
      'M4 3a1 1 0 0 1 1-1 1.3 1.3 0 0 1 .7.2l.933.6a1.3 1.3 0 0 0 1.4 0l.934-.6a1.3 1.3 0 0 1 1.4 0'
      'l.933.6a1.3 1.3 0 0 0 1.4 0l.933-.6a1.3 1.3 0 0 1 1.4 0l.934.6a1.3 1.3 0 0 0 1.4 0l.933-.6'
      'A1.3 1.3 0 0 1 19 2a1 1 0 0 1 1 1v18a1 1 0 0 1-1 1 1.3 1.3 0 0 1-.7-.2l-.933-.6a1.3 1.3 0 0 0-1.4 0'
      'l-.934.6a1.3 1.3 0 0 1-1.4 0l-.933-.6a1.3 1.3 0 0 0-1.4 0l-.933.6a1.3 1.3 0 0 1-1.4 0l-.934-.6'
      'a1.3 1.3 0 0 0-1.4 0l-.933.6a1.3 1.3 0 0 1-.7.2 1 1 0 0 1-1-1z',
    ),
  ]),
  refreshCw([
    _Path('M3 12a9 9 0 0 1 9-9 9.75 9.75 0 0 1 6.74 2.74L21 8'),
    _Path('M21 3v5h-5'),
    _Path('M21 12a9 9 0 0 1-9 9 9.75 9.75 0 0 1-6.74-2.74L3 16'),
    _Path('M8 16H3v5'),
  ]),
  search([_Path('m21 21-4.34-4.34'), _Circle(11, 11, 8)]),
  server([
    _Rect(2, 2, 20, 8, 2),
    _Rect(2, 14, 20, 8, 2),
    _Line(6, 6, 6.01, 6),
    _Line(6, 18, 6.01, 18),
  ]),
  settings2([
    _Path('M14 17H5'),
    _Path('M19 7h-9'),
    _Circle(17, 17, 3),
    _Circle(7, 7, 3),
  ]),
  shoppingBag([
    _Path('M16 10a4 4 0 0 1-8 0'),
    _Path('M3.103 6.034h17.794'),
    _Path(
      'M3.4 5.467a2 2 0 0 0-.4 1.2V20a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V6.667a2 2 0 0 0-.4-1.2l-2-2.667A2 2 0 0 0 17 2H7a2 2 0 0 0-1.6.8z',
    ),
  ]),
  shoppingCart([
    _Circle(8, 21, 1),
    _Circle(19, 21, 1),
    _Path(
      'M2.05 2.05h2l2.66 12.42a2 2 0 0 0 2 1.58h9.78a2 2 0 0 0 1.95-1.57l1.65-7.43H5.12',
    ),
  ]),
  smartphone([_Rect(5, 2, 14, 20, 2), _Path('M12 18h.01')]),
  sparkles([
    _Path(
      'M11.017 2.814a1 1 0 0 1 1.966 0l1.051 5.558a2 2 0 0 0 1.594 1.594l5.558 1.051a1 1 0 0 1 0 1.966'
      'l-5.558 1.051a2 2 0 0 0-1.594 1.594l-1.051 5.558a1 1 0 0 1-1.966 0l-1.051-5.558a2 2 0 0 0-1.594-1.594'
      'l-5.558-1.051a1 1 0 0 1 0-1.966l5.558-1.051a2 2 0 0 0 1.594-1.594z',
    ),
    _Path('M20 2v4'),
    _Path('M22 4h-4'),
    _Circle(4, 20, 2),
  ]),
  userRound([_Circle(12, 8, 5), _Path('M20 21a8 8 0 0 0-16 0')]),
  utensilsCrossed([
    _Path('m16 2-2.3 2.3a3 3 0 0 0 0 4.2l1.8 1.8a3 3 0 0 0 4.2 0L22 8'),
    _Path(
      'M15 15 3.3 3.3a4.2 4.2 0 0 0 0 6l7.3 7.3c.7.7 2 .7 2.8 0L15 15Zm0 0 7 7',
    ),
    _Path('m2.1 21.8 6.4-6.3'),
    _Path('m19 5-7 7'),
  ]),
  sun([
    _Circle(12, 12, 4),
    _Path('M12 2v2'),
    _Path('M12 20v2'),
    _Path('m4.93 4.93 1.41 1.41'),
    _Path('m17.66 17.66 1.41 1.41'),
    _Path('M2 12h2'),
    _Path('M20 12h2'),
    _Path('m6.34 17.66-1.41 1.41'),
    _Path('m19.07 4.93-1.41 1.41'),
  ]),
  trendingDown([_Path('M22 17 13.5 8.5 8.5 13.5 2 7'), _Path('M16 17h6v-6')]),
  trendingUp([_Path('M22 7 13.5 15.5 8.5 10.5 2 17'), _Path('M16 7h6v6')]),
  wallet([
    _Path(
      'M19 7V4a1 1 0 0 0-1-1H5a2 2 0 0 0 0 4h15a1 1 0 0 1 1 1v4h-3a2 2 0 0 0 0 4h3a1 1 0 0 0 1-1v-2a1 1 0 0 0-1-1',
    ),
    _Path('M3 5v14a2 2 0 0 0 2 2h15a1 1 0 0 0 1-1v-4'),
  ]),
  x([_Path('M18 6 6 18'), _Path('m6 6 12 12')]),
  zap([
    _Path(
      'M4 14a1 1 0 0 1-.78-1.63l9.9-10.2a.5.5 0 0 1 .86.46l-1.92 6.02A1 1 0 0 0 13 10h7a1 1 0 0 1 .78 1.63'
      'l-9.9 10.2a.5.5 0 0 1-.86-.46l1.92-6.02A1 1 0 0 0 11 14z',
    ),
  ]);

  const Lucide(this._shapes);

  final List<_Shape> _shapes;

  static final _paths = <Lucide, Path>{};

  Path get path => _paths.putIfAbsent(this, () {
    final combined = Path();
    for (final shape in _shapes) {
      combined.addPath(shape.toPath(), Offset.zero);
    }
    return combined;
  });
}

sealed class _Shape {
  const _Shape();

  Path toPath();
}

class _Path extends _Shape {
  const _Path(this.d);

  final String d;

  @override
  Path toPath() => parseSvgPathData(d);
}

class _Rect extends _Shape {
  const _Rect(this.x, this.y, this.width, this.height, this.radius);

  final double x, y, width, height, radius;

  @override
  Path toPath() => Path()
    ..addRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, width, height),
        Radius.circular(radius),
      ),
    );
}

class _Circle extends _Shape {
  const _Circle(this.cx, this.cy, this.r);

  final double cx, cy, r;

  @override
  Path toPath() =>
      Path()..addOval(Rect.fromCircle(center: Offset(cx, cy), radius: r));
}

class _Line extends _Shape {
  const _Line(this.x1, this.y1, this.x2, this.y2);

  final double x1, y1, x2, y2;

  @override
  Path toPath() => Path()
    ..moveTo(x1, y1)
    ..lineTo(x2, y2);
}

class LucideIcon extends StatelessWidget {
  const LucideIcon(
    this.icon, {
    super.key,
    this.size = 24,
    this.color,
    this.strokeWidth = 2,
  });

  final Lucide icon;
  final double size;
  final Color? color;

  /// In the icon's own 24-unit grid, like Lucide's `strokeWidth` prop - so
  /// it scales with [size] the same way it does on the web.
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    final color =
        this.color ?? IconTheme.of(context).color ?? const Color(0xFFFFFFFF);
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _LucidePainter(icon, color, strokeWidth)),
      ),
    );
  }
}

class _LucidePainter extends CustomPainter {
  _LucidePainter(this.icon, this.color, this.strokeWidth);

  final Lucide icon;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    canvas.drawPath(
      icon.path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(_LucidePainter old) =>
      old.icon != icon || old.color != color || old.strokeWidth != strokeWidth;
}
