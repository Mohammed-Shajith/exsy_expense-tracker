import 'package:flutter/widgets.dart';

/// Builds [builder] with `seen` false until 40% of the child has scrolled
/// onto the screen, then true for good - so a chart draws itself in when
/// it's looked at, not off-screen when the page opens. Seen straight away
/// when the phone asks for no animations.
class OnSight extends StatefulWidget {
  const OnSight({super.key, this.id, required this.builder});

  /// Names this card's animation. Once played, it isn't played again when
  /// the page is rebuilt (switching tabs and back) - it just shows.
  final String? id;

  static final _played = <String>{};

  final Widget Function(BuildContext context, bool seen) builder;

  @override
  State<OnSight> createState() => _OnSightState();
}

class _OnSightState extends State<OnSight> {
  late bool _seen = widget.id != null && OnSight._played.contains(widget.id);
  ScrollPosition? _position;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) || _seen) {
      _seen = true;
      _detach();
      return;
    }
    final position = Scrollable.maybeOf(context)?.position;
    if (position != _position && !_seen) {
      _detach();
      _position = position?..addListener(_check);
    }
  }

  void _detach() {
    _position?.removeListener(_check);
    _position = null;
  }

  void _check() {
    if (_seen || !mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    final top = box.localToGlobal(Offset.zero).dy;
    final height = box.size.height;
    final screen = MediaQuery.sizeOf(context).height;
    final shown = (top + height).clamp(0.0, screen) - top.clamp(0.0, screen);
    if (height > 0 && shown >= height * 0.4) {
      setState(() => _seen = true);
      if (widget.id != null) OnSight._played.add(widget.id!);
      _detach();
    }
  }

  @override
  void dispose() {
    _detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _seen);
}
