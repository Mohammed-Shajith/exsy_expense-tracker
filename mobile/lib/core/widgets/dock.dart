import 'package:flutter/material.dart';

import '../theme/app_text.dart';
import '../theme/exsy_palette.dart';
import 'lucide_icon.dart';

/// One tab in the [Dock].
typedef DockTab = ({String label, Lucide icon});

/// The bottom bar: a dark pill of tabs - the current one a light pill with
/// its icon and name, the others icons only - and beside it the round +
/// button. Dark in both modes.
class Dock extends StatelessWidget {
  const Dock({
    super.key,
    required this.tabs,
    required this.current,
    required this.onSelect,
    required this.onAdd,
    this.addLabel = 'Add a payment',
  });

  final List<DockTab> tabs;
  final int current;
  final ValueChanged<int> onSelect;
  final VoidCallback onAdd;
  final String addLabel;

  static const _ease = Cubic(0.2, 0.8, 0.2, 1);
  static const _labelStyle = TextStyle(
    fontFamily: AppText.sans,
    fontSize: 14,
    height: 1,
    fontWeight: FontWeight.w600,
    color: ExsyPalette.ink,
  );

  /// What the open tab needs: padding, icon, gap and its name.
  static double _openWidth(String label) {
    final tp = TextPainter(
      text: TextSpan(text: label, style: _labelStyle),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    return 14 + 21 + 8 + tp.width + 18;
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 64,
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: ExsyPalette.dock,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: ExsyPalette.dockLine),
              boxShadow: const [
                BoxShadow(
                  color: Color(0xB3000000),
                  blurRadius: 40,
                  spreadRadius: -12,
                  offset: Offset(0, 20),
                ),
              ],
            ),
            // Every tab keeps its place in the tree and animates its width:
            // the open one grows to show its name while the one before
            // folds back to an icon, the others sharing the rest.
            child: LayoutBuilder(
              builder: (context, box) {
                final open = _openWidth(tabs[current].label)
                    .clamp(0.0, box.maxWidth - (tabs.length - 1) * 40);
                final rest = (box.maxWidth - open) / (tabs.length - 1);
                return Row(
                  children: [
                    for (final (i, tab) in tabs.indexed)
                      _DockTab(
                        key: ValueKey(tab.label),
                        tab: tab,
                        active: i == current,
                        width: i == current ? open : rest,
                        onTap: () => onSelect(i),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
        const SizedBox(width: 10),
        AddButton(onPressed: onAdd, label: addLabel),
      ],
    );
  }
}

class _DockTab extends StatelessWidget {
  const _DockTab({
    super.key,
    required this.tab,
    required this.active,
    required this.width,
    required this.onTap,
  });

  final DockTab tab;
  final bool active;
  final double width;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colour = active ? ExsyPalette.ink : ExsyPalette.dockIcon;
    return Semantics(
      button: true,
      selected: active,
      label: tab.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 400),
          curve: Dock._ease,
          width: width,
          height: 50,
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.white.withValues(alpha: 0),
            borderRadius: BorderRadius.circular(999),
          ),
          child: ClipRect(
            child: AnimatedPadding(
              duration: const Duration(milliseconds: 400),
              curve: Dock._ease,
              padding: EdgeInsets.only(left: active ? 14 : (width - 21) / 2),
              child: OverflowBox(
                maxWidth: double.infinity,
                alignment: Alignment.centerLeft,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TweenAnimationBuilder<Color?>(
                      tween: ColorTween(end: colour),
                      duration: const Duration(milliseconds: 300),
                      builder: (context, c, _) => LucideIcon(
                        tab.icon,
                        size: 21,
                        strokeWidth: 2,
                        color: c ?? colour,
                      ),
                    ),
                    AnimatedOpacity(
                      duration: const Duration(milliseconds: 300),
                      opacity: active ? 1 : 0,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          tab.label,
                          maxLines: 1,
                          softWrap: false,
                          style: Dock._labelStyle,
                        ),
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
  }
}

/// The round + : a glossy yellow-green ball that dips while pressed.
class AddButton extends StatefulWidget {
  const AddButton({
    super.key,
    required this.onPressed,
    required this.label,
    this.size = 64,
  });

  final VoidCallback onPressed;
  final String label;
  final double size;

  @override
  State<AddButton> createState() => _AddButtonState();
}

class _AddButtonState extends State<AddButton> {
  bool _pressed = false;

  void _press(bool down) => setState(() => _pressed = down);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: widget.onPressed,
        onTapDown: (_) => _press(true),
        onTapUp: (_) => _press(false),
        onTapCancel: () => _press(false),
        child: AnimatedScale(
          duration: const Duration(milliseconds: 160),
          scale: _pressed ? 0.94 : 1,
          child: Container(
            width: widget.size,
            height: widget.size,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                center: Alignment(-0.36, -0.48),
                radius: 0.9,
                colors: ExsyPalette.fab,
                stops: [0, 0.42, 1],
              ),
              boxShadow: [
                BoxShadow(
                  color: Color(0x998FB22A),
                  blurRadius: 24,
                  spreadRadius: -6,
                  offset: Offset(0, 10),
                ),
              ],
            ),
            child: const LucideIcon(
              Lucide.plus,
              size: 26,
              strokeWidth: 2.2,
              color: ExsyPalette.inkGold,
            ),
          ),
        ),
      ),
    );
  }
}
