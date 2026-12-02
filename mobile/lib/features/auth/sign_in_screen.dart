import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_drawing/path_drawing.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/exsy_palette.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/fox.dart';
import '../../core/widgets/lucide_icon.dart';
import '../../core/widgets/mesh_card.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/parts.dart';
import '../../core/widgets/sheet.dart';
import '../../data/backup/backup_lock.dart';
import 'auth_controller.dart';
import 'auth_layout.dart';

/// The first screen of a new install, and after signing out: Welcome - a
/// fan of three cards, the fox, and a swipe that signs in with Google, the
/// only way into exsy.
class SignInScreen extends ConsumerWidget {
  const SignInScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final busy = auth.status == AuthStatus.signingIn;
    final needsCode = auth.needsCode;
    if (needsCode != null) return _SpareCodeStep(kind: needsCode);
    final p = context.palette;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: p.isDark ? Brightness.light : Brightness.dark,
        systemNavigationBarColor: p.bg,
        systemNavigationBarIconBrightness: p.isDark
            ? Brightness.light
            : Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: p.bg,
        body: Stack(
          children: [
            const Positioned.fill(child: PageBackdrop()),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const ExsyWordmark(),
                              const Spacer(),
                              const ThemeToggle(),
                            ],
                          ),
                          const SizedBox(height: 18),
                          const _WelcomeFan(),
                          const SizedBox(height: 22),
                          Reveal.fadeUp(
                            child: Text.rich(
                              TextSpan(
                                style: TextStyle(
                                  fontFamily: AppText.display,
                                  fontSize: 36,
                                  height: 1.08,
                                  fontWeight: FontWeight.w500,
                                  letterSpacing: -0.9,
                                  color: p.text,
                                ),
                                children: [
                                  const TextSpan(text: 'Welcome to '),
                                  WidgetSpan(
                                    alignment: PlaceholderAlignment.baseline,
                                    baseline: TextBaseline.alphabetic,
                                    child: GoldShineText(
                                      'exsy',
                                      style: TextStyle(
                                        fontFamily: AppText.display,
                                        fontSize: 36,
                                        height: 1.08,
                                        fontWeight: FontWeight.w500,
                                        letterSpacing: -0.9,
                                        color: p.text,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Sign in with Google to keep your payments safe. They stay on this phone, and a copy goes to your own Google Drive.',
                            style: TextStyle(
                              fontFamily: AppText.sans,
                              fontSize: 14.5,
                              height: 1.5,
                              color: p.muted,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Center(
                            child: ExsyFox(
                              pose: busy ? FoxPose.cloud : FoxPose.wave,
                              height: 170,
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (busy)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Text(
                                'Checking your Drive for a backup…',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: AppText.sans,
                                  fontSize: 13,
                                  color: p.muted,
                                ),
                              ),
                            ),
                          if (auth.errorMessage != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Text(
                                auth.errorMessage!,
                                style: const TextStyle(
                                  fontFamily: AppText.sans,
                                  color: AppColors.alert,
                                  fontSize: 12.5,
                                  height: 1.5,
                                ),
                              ),
                            ),
                          _SwipeToContinue(
                            busy: busy,
                            onDone: () => ref
                                .read(authControllerProvider.notifier)
                                .signIn(),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'No exsy servers. Your payments live only on your phone and in your Drive.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: AppText.sans,
                              fontSize: 11.5,
                              height: 1.5,
                              color: p.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Three cards fanned out, the front one tilted, the others peeking in from
/// the sides: swipe, tap a neighbour or tap a dot to bring another forward.
class _WelcomeFan extends StatefulWidget {
  const _WelcomeFan();

  @override
  State<_WelcomeFan> createState() => _WelcomeFanState();
}

class _WelcomeFanState extends State<_WelcomeFan>
    with SingleTickerProviderStateMixin {
  static const _cards = [
    ('Every UPI payment, caught', 'From bank SMS and app alerts, on its own.'),
    ('Backed up to your Drive', 'Uninstall, switch phones - nothing is lost.'),
    ('Split into spaces', 'Personal and Shop, apart in one sign-in.'),
  ];

  int _index = 0;
  double _drag = 0;
  late final AnimationController _settle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );

  @override
  void dispose() {
    _settle.dispose();
    super.dispose();
  }

  void _go(int i) {
    final target = i.clamp(0, _cards.length - 1);
    final from = _drag;
    _settle
      ..reset()
      ..addListener(
        () => setState(
          () =>
              _drag = from * (1 - Curves.easeOutCubic.transform(_settle.value)),
        ),
      )
      ..forward();
    setState(() => _index = target);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final families = [p.meshes.leaf, p.meshes.teal, p.meshes.pearl];
    return Column(
      children: [
        SizedBox(
          height: 232,
          child: LayoutBuilder(
            builder: (context, box) {
              final cardW = box.maxWidth * 0.74;
              final order = [for (var i = 0; i < _cards.length; i++) i]
                ..sort(
                  (a, b) => ((b - _index - _drag).abs()).compareTo(
                    (a - _index - _drag).abs(),
                  ),
                );
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragUpdate: (d) => setState(
                  () => _drag = (_drag - d.delta.dx / (cardW * 0.8)).clamp(
                    -0.9,
                    0.9,
                  ),
                ),
                onHorizontalDragEnd: (_) {
                  final move = _drag > 0.25 ? 1 : (_drag < -0.25 ? -1 : 0);
                  _drag = move == 0 ? _drag : _drag - move;
                  _go(_index + move);
                },
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    for (final i in order)
                      Builder(
                        builder: (context) {
                          final o = i - _index - _drag;
                          final near = (1 - o.abs()).clamp(0.0, 1.0);
                          return Positioned(
                            left: (box.maxWidth - cardW) / 2 + o * cardW * 0.82,
                            top: 12 + 12 * o.abs().clamp(0.0, 1.5),
                            width: cardW,
                            height: 190,
                            child: GestureDetector(
                              onTap: i == _index ? null : () => _go(i),
                              child: Opacity(
                                opacity: (0.45 + 0.55 * near).clamp(0.0, 1.0),
                                child: Transform.rotate(
                                  angle: (-5 + o * 8) * math.pi / 180,
                                  child: Transform.scale(
                                    scale: 1 - 0.05 * o.abs().clamp(0.0, 1.5),
                                    child: MeshCard(
                                      colors: families[i],
                                      radius: 30,
                                      padding: const EdgeInsets.all(20),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            _cards[i].$1,
                                            style: TextStyle(
                                              fontFamily: AppText.display,
                                              fontSize: 21,
                                              height: 1.15,
                                              fontWeight: FontWeight.w600,
                                              letterSpacing: -0.3,
                                              color: families[i].onCard,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            _cards[i].$2,
                                            style: TextStyle(
                                              fontFamily: AppText.sans,
                                              fontSize: 13.5,
                                              height: 1.4,
                                              color: families[i].onCard
                                                  .withValues(alpha: 0.85),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              );
            },
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < _cards.length; i++)
              GestureDetector(
                onTap: () => _go(i),
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.all(5),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    width: i == _index ? 22 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      gradient: i == _index
                          ? const LinearGradient(
                              colors: [
                                ExsyPalette.leafDeep,
                                ExsyPalette.leafLight,
                              ],
                            )
                          : null,
                      color: i == _index ? null : p.track,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// "Continue with Google": a pill with the G on a knob that's dragged to
/// the right to sign in (or tapped).
class _SwipeToContinue extends StatefulWidget {
  const _SwipeToContinue({required this.busy, required this.onDone});

  final bool busy;
  final VoidCallback onDone;

  @override
  State<_SwipeToContinue> createState() => _SwipeToContinueState();
}

class _SwipeToContinueState extends State<_SwipeToContinue> {
  double _x = 0;
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return LayoutBuilder(
      builder: (context, box) {
        const knob = 56.0;
        final span = box.maxWidth - knob - 8;
        final fill = widget.busy ? span : _x.clamp(0.0, span);
        return GestureDetector(
          onTap: widget.busy ? null : widget.onDone,
          onHorizontalDragStart: (_) => setState(() => _dragging = true),
          onHorizontalDragUpdate: widget.busy
              ? null
              : (d) => setState(() => _x = (_x + d.delta.dx).clamp(0.0, span)),
          onHorizontalDragEnd: (_) {
            final done = _x > span * 0.8;
            setState(() {
              _dragging = false;
              _x = done ? span : 0;
            });
            if (done) widget.onDone();
          },
          child: Container(
            height: 64,
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: p.line2),
            ),
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                AnimatedContainer(
                  duration: Duration(milliseconds: _dragging ? 0 : 400),
                  curve: const Cubic(0.2, 0.8, 0.2, 1),
                  width: fill + knob + 8,
                  height: 64,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    gradient: const LinearGradient(
                      colors: [
                        ExsyPalette.leafDeep,
                        ExsyPalette.leaf,
                        ExsyPalette.leafLight,
                      ],
                    ),
                  ),
                ),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 40),
                    child: Opacity(
                      opacity: (1 - fill / (span * 0.7)).clamp(0.0, 1.0),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.busy
                                ? 'Signing in…'
                                : 'Continue with Google',
                            style: TextStyle(
                              fontFamily: AppText.sans,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: p.text,
                            ),
                          ),
                          const SizedBox(width: 10),
                          LucideIcon(
                            Lucide.chevronRight,
                            size: 18,
                            color: p.muted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                AnimatedPositioned(
                  duration: Duration(milliseconds: _dragging ? 0 : 400),
                  curve: const Cubic(0.2, 0.8, 0.2, 1),
                  left: 4 + fill,
                  child: Container(
                    width: knob,
                    height: knob,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Color(0x40000000),
                          blurRadius: 8,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Center(
                      child: widget.busy
                          ? const SizedBox.square(
                              dimension: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: ExsyPalette.leaf,
                              ),
                            )
                          : const SizedBox.square(
                              dimension: 24,
                              child: CustomPaint(painter: _GoogleGPainter()),
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The account's backup is under exsy's own lock and this phone has no key:
/// the spare code opens it. Without the code, starting fresh is the way on.
class _SpareCodeStep extends ConsumerStatefulWidget {
  const _SpareCodeStep({required this.kind});

  final CodeKind kind;

  @override
  ConsumerState<_SpareCodeStep> createState() => _SpareCodeStepState();
}

class _SpareCodeStepState extends ConsumerState<_SpareCodeStep> {
  final _code = TextEditingController();
  bool _working = false;
  bool _show = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    if (_code.text.trim().isEmpty) return;
    setState(() {
      _working = true;
      _error = null;
    });
    final problem = await ref
        .read(authControllerProvider.notifier)
        .unlock(_code.text);
    if (mounted) {
      setState(() {
        _working = false;
        _error = problem;
      });
    }
  }

  Future<void> _startOver() async {
    final confirmed = await showExsySheet<bool>(
      context,
      builder: (context) => SheetScaffold(
        eyebrow: 'NO SPARE CODE',
        title: 'Start fresh?',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              "Without the code, nobody can open your locked backup - not exsy, not Google. Starting fresh "
              'sets exsy up again on this phone, reading back your recent bank SMS, and its first backup '
              'replaces the locked one for good.',
              style: TextStyle(
                color: AppColors.quiet,
                fontSize: 13,
                height: 1.6,
              ),
            ),
            const SizedBox(height: 22),
            PrimaryButton(
              label: 'Start fresh',
              onPressed: () => Navigator.of(context).pop(true),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true)
      await ref.read(authControllerProvider.notifier).startOverWithoutCode();
  }

  @override
  Widget build(BuildContext context) {
    final exsyMade = widget.kind == CodeKind.exsy;
    return AuthLayout(
      eyebrow: "EXSY'S OWN LOCK",
      lead: 'Your backup',
      accent: 'is locked.',
      children: [
        Text(
          exsyMade
              ? "This account's backup uses exsy's own lock, and this phone doesn't have its key. Enter the spare "
                    'code exsy made for you - it looks like K7Q2M-4XD9P-…'
              : "This account's backup uses exsy's own lock, and this phone doesn't have its key. Enter the spare "
                    'code you made.',
          style: TextStyle(color: AppColors.quiet, fontSize: 13, height: 1.6),
        ),
        const SizedBox(height: 22),
        TextField(
          controller: _code,
          autofocus: true,
          autocorrect: false,
          enableSuggestions: false,
          obscureText: !exsyMade && !_show,
          textCapitalization: exsyMade
              ? TextCapitalization.characters
              : TextCapitalization.none,
          onSubmitted: (_) => _open(),
          style: exsyMade
              ? AppText.monoBold(14, color: AppColors.foreground)
              : const TextStyle(fontSize: 14),
          decoration: InputDecoration(
            hintText: 'Spare code',
            suffixIcon: exsyMade
                ? null
                : TextButton(
                    onPressed: () => setState(() => _show = !_show),
                    child: Text(
                      _show ? 'HIDE' : 'SHOW',
                      style: AppText.monoBold(9, color: AppColors.primary),
                    ),
                  ),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(
            _error!,
            style: const TextStyle(
              color: AppColors.alert,
              fontSize: 11,
              height: 1.5,
            ),
          ),
        ],
        const SizedBox(height: 20),
        PrimaryButton(
          label: 'Open my backup',
          loading: _working,
          onPressed: _open,
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            CompactButton(
              label: "I DON'T HAVE IT",
              filled: false,
              onPressed: _working ? () {} : _startOver,
            ),
            CompactButton(
              label: 'CANCEL',
              filled: false,
              onPressed: () =>
                  ref.read(authControllerProvider.notifier).cancelUnlock(),
            ),
          ],
        ),
      ],
    );
  }
}

/// Google's four-colour "G", from its 48-unit sign-in mark.
class _GoogleGPainter extends CustomPainter {
  const _GoogleGPainter();

  static final _parts = [
    (
      const Color(0xFFEA4335),
      'M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19'
          'C12.43 13.72 17.74 9.5 24 9.5z',
    ),
    (
      const Color(0xFF4285F4),
      'M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6'
          'c4.51-4.18 7.09-10.36 7.09-17.65z',
    ),
    (
      const Color(0xFFFBBC05),
      'M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24'
          'c0 3.88.92 7.54 2.56 10.78l7.97-6.19z',
    ),
    (
      const Color(0xFF34A853),
      'M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91'
          'l-7.98 6.19C6.51 42.62 14.62 48 24 48z',
    ),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 48, size.height / 48);
    for (final (color, path) in _parts) {
      canvas.drawPath(parseSvgPathData(path), Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_GoogleGPainter oldDelegate) => false;
}
