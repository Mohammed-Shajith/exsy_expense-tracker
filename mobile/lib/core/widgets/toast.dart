import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/exsy_palette.dart';

OverlayEntry? _current;
Timer? _hideTimer;

/// Shows a short lime-outlined message above the bottom nav for 2.5s
/// (`.toast`). A new toast replaces the one on screen.
void showToast(BuildContext context, String message) {
  final overlay = Overlay.of(context, rootOverlay: true);
  _hideTimer?.cancel();
  _current?.remove();
  final entry = OverlayEntry(builder: (context) => _Toast(message: message));
  _current = entry;
  overlay.insert(entry);
  _hideTimer = Timer(const Duration(milliseconds: 2500), () {
    if (_current == entry) {
      entry.remove();
      _current = null;
    }
  });
}

class _Toast extends StatelessWidget {
  const _Toast({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 24,
      right: 24,
      bottom: 104 + MediaQuery.paddingOf(context).bottom,
      child: IgnorePointer(
        child: Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
            builder: (context, t, child) => Opacity(
              opacity: t,
              child: Transform.translate(
                offset: Offset(0, 10 * (1 - t)),
                child: child,
              ),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: context.palette.pillBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  message,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    color: context.palette.pillFg,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
