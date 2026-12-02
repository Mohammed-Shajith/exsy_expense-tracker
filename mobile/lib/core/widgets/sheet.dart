import 'package:flutter/material.dart';

import '../theme/exsy_palette.dart';
import '../theme/app_text.dart';
import 'buttons.dart';
import 'lucide_icon.dart';

/// Opens a bottom action sheet in the design's style: dark panel with a
/// lime-olive top edge that rises over a dimmed screen.
Future<T?> showExsySheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: builder,
  );
}

/// The sheet's frame: a grab handle, the title with a close button, then
/// [child]. Scrolls when its content (or the keyboard) leaves too little
/// room.
class SheetScaffold extends StatelessWidget {
  const SheetScaffold({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.child,
  });

  final String eyebrow;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          border: Border(top: BorderSide(color: p.line2)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x66000000),
              blurRadius: 50,
              offset: Offset(0, -20),
            ),
          ],
        ),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            22,
            12,
            22,
            28 + (keyboard > 0 ? 0 : safeBottom),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: p.line2,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(eyebrow.toUpperCase(), style: AppText.label),
                        const SizedBox(height: 8),
                        Text(
                          title.endsWith('.')
                              ? title.substring(0, title.length - 1)
                              : title,
                          style: AppText.h2.copyWith(fontSize: 24),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  SquareIconButton(
                    icon: Lucide.x,
                    label: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              child,
            ],
          ),
        ),
      ),
    );
  }
}
