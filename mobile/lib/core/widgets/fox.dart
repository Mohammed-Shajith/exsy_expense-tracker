import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:path_drawing/path_drawing.dart';

import 'ambient.dart';
import 'brand_paths.dart';

/// What the fox is doing.
enum FoxPose { wave, cloud, phone, check, boxes, cheer }

/// exsy's fox mascot, drawn in code (no image files): a big glossy head on a
/// small body with a cream muzzle, dark-tipped ears, an exsy X badge on its
/// chest and a fluffy cream-tipped tail. It bobs, blinks and sways its tail;
/// the pose adds what it holds. Ported from the redesign prototype.
class ExsyFox extends StatefulWidget {
  const ExsyFox({super.key, this.pose = FoxPose.wave, this.height = 200});

  final FoxPose pose;
  final double height;

  @override
  State<ExsyFox> createState() => _ExsyFoxState();
}

class _ExsyFoxState extends State<ExsyFox> with AmbientMotion {
  static const _aspect = 200 / 228;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'exsy fox',
      image: true,
      child: SizedBox(
        width: widget.height * _aspect,
        height: widget.height,
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _FoxPainter(
              pose: widget.pose,
              clock: moving ? AmbientClock.instance : null,
            ),
          ),
        ),
      ),
    );
  }
}

const _ink = Color(0xFF0F300E);
const _paw = Color(0xFF154513);

Color _c(String hex, [double opacity = 1]) =>
    Color(int.parse('FF${hex.substring(1)}', radix: 16))
        .withValues(alpha: opacity);

class _FoxPainter extends CustomPainter {
  _FoxPainter({required this.pose, this.clock}) : super(repaint: clock);

  final FoxPose pose;
  final AmbientClock? clock;

  static final _x = parseSvgPathData(xMarkPath);

  late Canvas _canvas;

  Path _p(String d) => parseSvgPathData(d);

  Shader _radial(
    Rect r,
    double cx,
    double cy,
    double rad,
    List<(double, Color)> stops,
  ) => RadialGradient(
    center: Alignment(cx * 2 - 1, cy * 2 - 1),
    radius: rad,
    colors: [for (final s in stops) s.$2],
    stops: [for (final s in stops) s.$1],
  ).createShader(r);

  Shader _linear(Rect r, Offset a, Offset b, List<(double, Color)> stops) =>
      LinearGradient(
        begin: Alignment(a.dx * 2 - 1, a.dy * 2 - 1),
        end: Alignment(b.dx * 2 - 1, b.dy * 2 - 1),
        colors: [for (final s in stops) s.$2],
        stops: [for (final s in stops) s.$1],
      ).createShader(r);

  Paint _fur(Rect r) => Paint()
    ..shader = _radial(r, .35, .28, .85, [
      (0, _c('#C9DB5A')),
      (.45, _c('#6DB75C')),
      (1, _c('#215817')),
    ]);
  Paint _cream(Rect r) => Paint()
    ..shader = _radial(r, .5, .3, .8, [(0, _c('#FFFFFF')), (1, _c('#F1F7E4'))]);
  Paint _solid(Color c) => Paint()..color = c;

  void _path(String d, Paint Function(Rect) paint) {
    final path = _p(d);
    _canvas.drawPath(path, paint(path.getBounds()));
  }

  void _ellipse(
    double cx,
    double cy,
    double rx,
    double ry,
    Paint Function(Rect) paint,
  ) {
    final r = Rect.fromCenter(
      center: Offset(cx, cy),
      width: rx * 2,
      height: ry * 2,
    );
    _canvas.drawOval(r, paint(r));
  }

  void _stroke(String d, Color colour, double width) => _canvas.drawPath(
    _p(d),
    Paint()
      ..style = PaintingStyle.stroke
      ..color = colour
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round,
  );

  void _arm(String d, Offset hand) {
    final path = _p(d);
    _canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14
        ..strokeCap = StrokeCap.round
        ..shader = _linear(
          path.getBounds().inflate(7),
          const Offset(0, 0),
          const Offset(0, 1),
          [(0, _c('#6DB75C')), (1, _c('#5F9933'))],
        ),
    );
    _canvas.drawCircle(hand, 8, _solid(_paw));
    _canvas.drawCircle(
      hand + const Offset(-2, -3),
      2.5,
      _solid(const Color(0x40FFFFFF)),
    );
  }

  void _sparkle(double x, double y, double s, double delay, double t) {
    final twinkle = 0.65 + 0.35 * math.cos(((t + delay) / 1.8) * 2 * math.pi);
    _canvas.save();
    _canvas.translate(x, y);
    _canvas.scale(s * (0.7 + 0.3 * twinkle));
    _canvas.drawPath(
      _p(
        'M0 -10 C1.5 -2 2 -1.5 10 0 C2 1.5 1.5 2 0 10 C-1.5 2 -2 1.5 -10 0 C-2 -1.5 -1.5 -2 0 -10Z',
      ),
      _solid(_c('#C9DB5A', twinkle)),
    );
    _canvas.restore();
  }

  /// [angle] radians about ([ox], [oy]).
  void _rotated(double ox, double oy, double angle, VoidCallback draw) {
    _canvas.save();
    _canvas.translate(ox, oy);
    _canvas.rotate(angle);
    _canvas.translate(-ox, -oy);
    draw();
    _canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    _canvas = canvas;
    final t = clock?.seconds ?? 0;
    canvas.scale(size.width / 200, size.height / 228);
    canvas.translate(0, 18);

    final bob = clock == null
        ? 0.0
        : -(pose == FoxPose.cheer ? 10 : 4) *
              _tri(t, pose == FoxPose.cheer ? 0.9 : 2.6);
    final happy = pose == FoxPose.wave || pose == FoxPose.cheer;

    // Shadow.
    _ellipse(100, 200, 46, 7, (_) => _solid(const Color(0x47000000)));

    canvas.save();
    canvas.translate(0, bob);

    // Tail, swaying about its root.
    final sway = clock == null ? 0.0 : -7 * math.pi / 180 * _tri(t, 2.4);
    _rotated(124, 172, sway, () {
      _path(
        'M122 178 C162 188 186 150 172 116 C166 101 150 99 146 113 C158 132 150 160 120 166 Z',
        (r) => _solid(Colors.white)
          ..shader = _linear(r, const Offset(0, 1), const Offset(1, 0), [
            (0, _c('#215817')),
            (.6, _c('#7DBE4A')),
            (1, _c('#C5EBA3')),
          ]),
      );
      _path(
        'M172 116 C166 101 150 99 146 113 C152 119 162 121 172 116 Z',
        _cream,
      );
    });

    // Feet, body, belly, badge.
    _ellipse(84, 192, 13, 8, (_) => _solid(_paw));
    _ellipse(116, 192, 13, 8, (_) => _solid(_paw));
    _ellipse(100, 164, 34, 31, _fur);
    _ellipse(100, 172, 21, 20, _cream);
    canvas.drawCircle(const Offset(100, 170), 9.5, _solid(_c('#F9ECC7')));
    canvas.drawCircle(
      const Offset(100, 170),
      9.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = _c('#5F9933'),
    );
    canvas.save();
    canvas.translate(100, 170);
    canvas.scale(0.021);
    canvas.drawPath(_x, _solid(_c('#3B901A')));
    canvas.restore();

    // Neck shadow, ears, head.
    _ellipse(100, 135, 34, 8, (_) => _solid(_c('#154513', .28)));
    Paint ear(Rect r) => Paint()
      ..shader = _linear(r, const Offset(0, 0), const Offset(0, 1), [
        (0, _paw),
        (.3, _paw),
        (.42, _c('#7DBE4A')),
        (1, _c('#5F9933')),
      ]);
    _path('M60 80 L52 30 Q54 22 61 27 L94 58 Z', ear);
    _path('M140 80 L148 30 Q146 22 139 27 L106 58 Z', ear);
    _path('M64 70 L60 44 L82 60 Z', (_) => _solid(_c('#D5EBBA', .9)));
    _path('M136 70 L140 44 L118 60 Z', (_) => _solid(_c('#D5EBBA', .9)));
    _ellipse(100, 94, 53, 44, _fur);
    _path(
      'M54 104 Q60 134 100 136 Q140 134 146 104 Q128 117 113 110 Q105 105 100 105 Q95 105 87 110 Q72 117 54 104 Z',
      _cream,
    );
    canvas.save();
    canvas.translate(78, 66);
    canvas.rotate(-22 * math.pi / 180);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 34, height: 16),
      _solid(const Color(0x47FFFFFF)),
    );
    canvas.restore();

    // Eyes, blinking now and then.
    final blink = clock == null ? 1.0 : _blink(t);
    canvas.save();
    canvas.translate(100, 93);
    canvas.scale(1, blink);
    canvas.translate(-100, -93);
    _ellipse(80, 93, 8.5, 10.5, (_) => _solid(_ink));
    _ellipse(120, 93, 8.5, 10.5, (_) => _solid(_ink));
    canvas.drawCircle(const Offset(83, 88), 3.2, _solid(Colors.white));
    canvas.drawCircle(const Offset(123, 88), 3.2, _solid(Colors.white));
    canvas.drawCircle(
      const Offset(77.5, 97),
      1.4,
      _solid(const Color(0xB3FFFFFF)),
    );
    canvas.drawCircle(
      const Offset(117.5, 97),
      1.4,
      _solid(const Color(0xB3FFFFFF)),
    );
    canvas.restore();

    // Nose, mouth, cheeks.
    _ellipse(100, 111, 6.5, 4.8, (_) => _solid(_ink));
    _ellipse(98, 109.5, 2, 1.2, (_) => _solid(const Color(0x80FFFFFF)));
    if (happy) {
      _path('M93 118 Q100 130 107 118 Z', (_) => _solid(_c('#2A6E14')));
    } else {
      _stroke('M93 118 Q96.5 122 100 118 Q103.5 122 107 118', _ink, 2.2);
    }
    _ellipse(66, 112, 7, 4.5, (_) => _solid(const Color(0x47FF3D6E)));
    _ellipse(134, 112, 7, 4.5, (_) => _solid(const Color(0x47FF3D6E)));

    _props(t);
    canvas.restore();
  }

  void _props(double t) {
    final canvas = _canvas;
    void front() {
      _arm('M71 152 Q70 172 88 175', const Offset(88, 175));
      _arm('M129 152 Q130 172 112 175', const Offset(112, 175));
    }

    switch (pose) {
      case FoxPose.wave:
        _arm('M71 152 Q60 168 64 182', const Offset(64, 182));
        final wave = clock == null ? 0.0 : -16 * math.pi / 180 * _tri(t, 1.2);
        _rotated(
          129,
          150,
          wave,
          () => _arm('M129 150 Q156 130 162 102', const Offset(162, 102)),
        );
        _sparkle(180, 70, 0.9, 0, t);
        _sparkle(24, 96, 0.6, 0.7, t);
      case FoxPose.cloud:
        _arm('M70 148 Q30 112 58 26', const Offset(58, 26));
        _arm('M130 148 Q170 112 142 26', const Offset(142, 26));
        final lift = clock == null ? 0.0 : -5 * _tri(t, 2.2);
        canvas.save();
        canvas.translate(0, lift);
        for (final (cx, cy, r) in const [
          (80.0, 6.0, 15.0),
          (101.0, -3.0, 19.0),
          (121.0, 8.0, 13.0),
        ]) {
          canvas.drawCircle(Offset(cx, cy), r, _solid(Colors.white));
        }
        canvas.drawRRect(
          RRect.fromLTRBR(66, 6, 134, 22, const Radius.circular(8)),
          _solid(Colors.white),
        );
        _stroke('M100 17 V3 M94 8 L100 2 L106 8', _c('#3B901A'), 3.5);
        canvas.restore();
      case FoxPose.phone:
        canvas.drawRRect(
          RRect.fromLTRBR(84, 152, 116, 196, const Radius.circular(7)),
          _solid(_ink),
        );
        canvas.drawRRect(
          RRect.fromLTRBR(88, 157, 112, 188, const Radius.circular(3)),
          _solid(_c('#C9DB5A')),
        );
        canvas.drawRRect(
          RRect.fromLTRBR(91, 162, 109, 166, const Radius.circular(2)),
          _solid(Colors.white),
        );
        canvas.drawRRect(
          RRect.fromLTRBR(91, 170, 103, 174, const Radius.circular(2)),
          _solid(Colors.white),
        );
        front();
        // The ₹ 348 bubble pops in and out.
        final k = clock == null ? 1.0 : (t % 2.4) / 2.4;
        final scale = k < 0.15
            ? k / 0.15
            : (k < 0.8 ? 1.0 : 1 - (k - 0.8) / 0.2 * 0.1);
        final fade = k < 0.8 ? 1.0 : 1 - (k - 0.8) / 0.2;
        canvas.save();
        canvas.translate(150, 66);
        canvas.scale(scale);
        canvas.translate(-150, -66);
        final bubble = _solid(Colors.white.withValues(alpha: fade));
        canvas.drawRRect(
          RRect.fromLTRBR(140, 36, 196, 62, const Radius.circular(13)),
          bubble,
        );
        canvas.drawPath(_p('M148 60 L142 72 L158 61Z'), bubble);
        final tp = TextPainter(
          text: TextSpan(
            text: '₹ 348',
            style: TextStyle(
              fontFamily: 'SpaceGrotesk',
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
              color: _c('#215817', fade),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(168 - tp.width / 2, 49 - tp.height / 2));
        canvas.restore();
      case FoxPose.check:
        canvas.drawRRect(
          RRect.fromLTRBR(74, 146, 126, 198, const Radius.circular(7)),
          _solid(_c('#F9ECC7')),
        );
        canvas.drawRRect(
          RRect.fromLTRBR(74, 146, 126, 198, const Radius.circular(7)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..color = _c('#2A6E14'),
        );
        canvas.drawRRect(
          RRect.fromLTRBR(88, 141, 112, 150, const Radius.circular(3)),
          _solid(_c('#2A6E14')),
        );
        for (var i = 0; i < 3; i++) {
          final y = [159.0, 172.0, 185.0][i];
          // Each tick draws itself in turn.
          final k = clock == null
              ? 1.0
              : (((t % 2.4) - i * 0.35) / 0.72).clamp(0.0, 1.0);
          final tick = _p('M81 $y l4 4 l8 -8');
          for (final m in tick.computeMetrics()) {
            canvas.drawPath(
              m.extractPath(0, m.length * k),
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 3
                ..strokeCap = StrokeCap.round
                ..strokeJoin = StrokeJoin.round
                ..color = _c('#3B901A'),
            );
          }
          canvas.drawRRect(
            RRect.fromLTRBR(
              97,
              y - 2,
              97 + (i == 2 ? 14 : 22),
              y + 3,
              const Radius.circular(2.5),
            ),
            _solid(_c('#E4F2D2')),
          );
        }
        front();
      case FoxPose.boxes:
        final a = clock == null ? 0.0 : -5 * _tri(t, 1.8);
        final b = clock == null ? 0.0 : -5 * _tri(t + 0.3, 1.8);
        canvas.save();
        canvas.translate(0, a);
        canvas.drawRRect(
          RRect.fromLTRBR(66, 156, 98, 188, const Radius.circular(7)),
          _solid(_c('#3B901A')),
        );
        canvas.drawRRect(
          RRect.fromLTRBR(74, 164, 90, 168, const Radius.circular(2)),
          _solid(_c('#EEF6EF')),
        );
        canvas.restore();
        canvas.save();
        canvas.translate(0, b);
        canvas.drawRRect(
          RRect.fromLTRBR(102, 150, 134, 182, const Radius.circular(7)),
          _solid(_c('#C9DB5A')),
        );
        canvas.drawRRect(
          RRect.fromLTRBR(110, 158, 126, 162, const Radius.circular(2)),
          _solid(Colors.white),
        );
        canvas.restore();
        front();
      case FoxPose.cheer:
        _arm('M70 148 Q48 128 46 104', const Offset(46, 104));
        _arm('M130 148 Q152 128 154 104', const Offset(154, 104));
        _sparkle(26, 60, 0.9, 0, t);
        _sparkle(176, 52, 1, 0.4, t);
        _sparkle(170, 150, 0.6, 0.8, t);
        _sparkle(28, 150, 0.55, 1.1, t);
    }
  }

  /// 0 → 1 → 0 over [period] seconds, eased (CSS `alternate`).
  static double _tri(double t, double period) {
    final p = (t / period) % 2;
    return Curves.easeInOut.transform(p <= 1 ? p : 2 - p);
  }

  /// Eyes shut for a moment every 4.5 s.
  static double _blink(double t) {
    final k = (t % 4.5) / 4.5;
    if (k < 0.92 || k > 0.98) return 1;
    return k < 0.95
        ? 1 - (k - 0.92) / 0.03 * 0.9
        : 0.1 + (k - 0.95) / 0.03 * 0.9;
  }

  @override
  bool shouldRepaint(_FoxPainter old) => old.pose != pose || old.clock != clock;
}
