import 'dart:async';

import 'package:flutter/widgets.dart';

/// One slow clock for the motion that runs by itself - drifting blobs on
/// coloured cards, the gold shine, live dots. They all move slowly, so
/// about 20 updates a second is smooth, and sharing one clock means one
/// redraw for all of them instead of each keeping the phone drawing at its
/// full rate. Runs only while something is watching and exsy is on screen.
class AmbientClock extends ChangeNotifier with WidgetsBindingObserver {
  AmbientClock._();

  static final instance = AmbientClock._();

  static const _step = Duration(milliseconds: 50);

  final Stopwatch _watch = Stopwatch();
  Timer? _timer;
  int _watchers = 0;
  bool _observing = false;
  bool _foreground = true;

  /// Seconds since the clock first ran.
  double get seconds =>
      _watch.elapsedMicroseconds / Duration.microsecondsPerSecond;

  /// Starts watching; pair each call with [unwatch].
  void watch() {
    _watchers++;
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
    _update();
  }

  void unwatch() {
    _watchers--;
    _update();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _update();
  }

  void _update() {
    final run = _watchers > 0 && _foreground;
    if (run && _timer == null) {
      _watch.start();
      _timer = Timer.periodic(_step, (_) => notifyListeners());
    } else if (!run && _timer != null) {
      _timer!.cancel();
      _timer = null;
      _watch.stop();
    }
  }
}

/// Watches the [AmbientClock] while it's on screen and animations are
/// allowed; [builder] gets the clock's seconds, or null when still.
mixin AmbientMotion<T extends StatefulWidget> on State<T> {
  bool _moving = false;

  /// False when the phone asks for no animations, or the screen is off
  /// stage (behind another page).
  bool get moving => _moving;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final allowed =
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    if (allowed == _moving) return;
    _moving = allowed;
    allowed ? AmbientClock.instance.watch() : AmbientClock.instance.unwatch();
  }

  @override
  void dispose() {
    if (_moving) AmbientClock.instance.unwatch();
    super.dispose();
  }
}

/// A triangle wave from 0 to 1 and back over [period] seconds, eased at
/// each end - CSS's `ease-in-out infinite alternate`.
double alternate(double seconds, double period) {
  final p = (seconds / period) % 2;
  final t = p <= 1 ? p : 2 - p;
  return Curves.easeInOut.transform(t);
}
