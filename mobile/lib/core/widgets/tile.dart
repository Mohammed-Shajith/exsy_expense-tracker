import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../theme/exsy_palette.dart';
import 'lucide_icon.dart';

/// A frosted-glass dashboard tile (`.tile`): see-through raised panel with a
/// light edge, a glint across the top and a faint lime sheen in the far
/// corner. When tappable it lifts and its edge warms to lime while pressed -
/// the design's hover state, for touch.
///
/// The glass is drawn without a live backdrop blur: what sits behind a tile
/// is the already-blurred glow under the tile grid, which reads the same
/// through a translucent panel and costs nothing while scrolling.
class Tile extends StatefulWidget {
  const Tile({
    super.key,
    required this.child,
    this.height,
    this.color,
    this.borderColor,
    this.padding,
    this.onTap,
  });

  final Widget child;
  final double? height;

  /// The glass tint; [AppColors.glassSurface] by default.
  final Color? color;
  final Color? borderColor;

  /// 15px, or 11px on compact phones.
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;

  @override
  State<Tile> createState() => _TileState();
}

class _TileState extends State<Tile> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(22);
    final tile = AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      height: widget.height,
      transform: Matrix4.translationValues(0, _pressed ? -3 : 0, 0),
      decoration: BoxDecoration(
        color: widget.color ?? AppColors.surface,
        borderRadius: radius,
        border: Border.all(
          color: _pressed
              ? AppColors.limeDim
              : (widget.borderColor ?? AppColors.glassBorder),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.background.withValues(alpha: 0.44),
            blurRadius: 28,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          children: [
            Padding(
              padding:
                  widget.padding ??
                  EdgeInsets.all(isCompactWidth(context) ? 11 : 15),
              child: widget.child,
            ),
          ],
        ),
      ),
    );
    if (widget.onTap == null) return tile;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onTapDown: (_) => _setPressed(true),
      onTapUp: (_) => _setPressed(false),
      onTapCancel: () => _setPressed(false),
      child: tile,
    );
  }
}

/// Phones 360dp wide or less get the design's tighter tile layout.
bool isCompactWidth(BuildContext context) =>
    MediaQuery.sizeOf(context).width <= 360;

/// Mono label on the left, lime icon badge on the right (`.tile-head`).
class TileHead extends StatelessWidget {
  const TileHead({
    super.key,
    required this.label,
    required this.icon,
    this.iconSize = 18,
  });

  final String label;
  final Lucide icon;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final style = isCompactWidth(context)
        ? AppText.label.copyWith(fontSize: 8)
        : AppText.label;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: style,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        IconBadge(icon: icon, iconSize: iconSize),
      ],
    );
  }
}

/// 29px lime icon on a raised square (`.tile-icon`).
class IconBadge extends StatelessWidget {
  const IconBadge({super.key, required this.icon, this.iconSize = 18});

  final Lucide icon;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 29,
      height: 29,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(7),
      ),
      child: LucideIcon(icon, size: iconSize, color: AppColors.primary),
    );
  }
}

/// A notice: an icon in a tinted circle, a title, a line or two, and what
/// the user can do about it - something to switch on or decide.
class NoticeBanner extends StatelessWidget {
  const NoticeBanner({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    required this.actions,
  });

  final Lucide icon;
  final String title;
  final String body;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 16, 16),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: p.line),
        boxShadow: p.cardShadow,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment(-0.6, -1),
                end: Alignment(0.6, 1),
                colors: [Color(0x57C9DB5A), Color(0x0F3B901A)],
              ),
            ),
            child: Center(
              child: LucideIcon(icon, size: 18, color: p.highlight),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: AppText.sans,
                    fontSize: 14,
                    height: 1.25,
                    fontWeight: FontWeight.w600,
                    color: p.text,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: TextStyle(
                    fontFamily: AppText.sans,
                    fontSize: 12.5,
                    height: 1.45,
                    color: p.muted,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: actions),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
