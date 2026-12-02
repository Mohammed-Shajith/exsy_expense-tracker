import 'package:flutter/material.dart';
import 'package:path_drawing/path_drawing.dart';

import '../theme/exsy_palette.dart';
import 'brand_paths.dart';

/// The yellow-green the X mark is filled with when it stands alone.
const xMarkGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFFF0F7B8), Color(0xFFC9DB4A), Color(0xFF8CAE24)],
  stops: [0, 0.55, 1],
);

/// The exsy X mark. Vector, so it's sharp at any size; [height] is the
/// mark's height. Filled with [color], or the yellow-green gradient.
class ExsyMark extends StatelessWidget {
  const ExsyMark({super.key, this.height = 24, this.color});

  final double height;
  final Color? color;

  static final Path _path = parseSvgPathData(xMarkPath);
  static final Rect _box = Rect.fromLTWH(
    xMarkViewBox[0],
    xMarkViewBox[1],
    xMarkViewBox[2],
    xMarkViewBox[3],
  );

  static double widthFor(double height) => height * _box.width / _box.height;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'exsy',
      image: true,
      child: CustomPaint(
        size: Size(widthFor(height), height),
        painter: _MarkPainter(
          path: _path,
          box: _box,
          color: color,
          gradient: color == null ? xMarkGradient : null,
        ),
      ),
    );
  }
}

/// The "eXsy" wordmark, as in the header. [height] is the whole mark's;
/// coloured like the text around it unless [color] says otherwise.
class ExsyWordmark extends StatelessWidget {
  const ExsyWordmark({super.key, this.height = 21, this.color});

  final double height;
  final Color? color;

  static final Path _path = parseSvgPathData(wordmarkPath);
  static final Rect _box = Rect.fromLTWH(
    wordmarkViewBox[0],
    wordmarkViewBox[1],
    wordmarkViewBox[2],
    wordmarkViewBox[3],
  );

  static double widthFor(double height) => height * _box.width / _box.height;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'exsy',
      image: true,
      child: CustomPaint(
        size: Size(widthFor(height), height),
        painter: _MarkPainter(
          path: _path,
          box: _box,
          color: color ?? context.palette.text,
        ),
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter({
    required this.path,
    required this.box,
    this.color,
    this.gradient,
  });

  final Path path;
  final Rect box;
  final Color? color;
  final Gradient? gradient;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.height / box.height);
    canvas.translate(-box.left, -box.top);
    final paint = Paint()..isAntiAlias = true;
    final gradient = this.gradient;
    if (gradient != null) {
      paint.shader = gradient.createShader(path.getBounds());
    } else {
      paint.color = color ?? const Color(0xFFFFFFFF);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.color != color || old.path != path || old.gradient != gradient;
}
