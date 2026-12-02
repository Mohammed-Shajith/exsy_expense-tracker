import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/lucide_icon.dart';
import '../../data/app_providers.dart';
import '../../data/local/app_database.dart';
import '../transactions/month_transactions_screen.dart';
import '../transactions/transaction_display.dart';

/// Opens the spending calendar as a popover below [anchor] (the spend
/// card's calendar tab), right-aligned to it. It floats over the page
/// without blocking it: a touch anywhere outside it - a tap, or the start of
/// a scroll - fades it away and carries on to whatever was touched, so the
/// page is never stuck behind it.
void showSpendingCalendar(BuildContext context, {required Rect anchor}) {
  final overlay = Overlay.of(context);
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) =>
        _CalendarPopover(anchor: anchor, onGone: () => entry.remove()),
  );
  overlay.insert(entry);
}

class _CalendarPopover extends StatefulWidget {
  const _CalendarPopover({required this.anchor, required this.onGone});

  final Rect anchor;
  final VoidCallback onGone;

  @override
  State<_CalendarPopover> createState() => _CalendarPopoverState();
}

class _CalendarPopoverState extends State<_CalendarPopover>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  )..forward();
  bool _closing = false;

  Future<void> _close() async {
    if (_closing) return;
    _closing = true;
    await _c.reverse();
    widget.onGone();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final width = (screen.width - 34).clamp(0.0, 340.0);
    final right = (screen.width - widget.anchor.right).clamp(
      17.0,
      screen.width - width - 17,
    );
    final top = widget.anchor.bottom + 12;
    final t = CurvedAnimation(parent: _c, curve: Curves.easeOut);
    return Stack(
      children: [
        // Sees every touch, but lets it through to the page too.
        Positioned.fill(
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (_) => _close(),
            child: const SizedBox.expand(),
          ),
        ),
        Positioned(
          top: top,
          right: right,
          width: width,
          child: FadeTransition(
            opacity: t,
            child: AnimatedBuilder(
              animation: t,
              builder: (context, child) => Transform.translate(
                offset: Offset(0, -8 * (1 - t.value)),
                child: Transform.scale(
                  scale: 0.95 + 0.05 * t.value,
                  alignment: Alignment.topRight,
                  child: child,
                ),
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: screen.height - top - 24,
                ),
                child: _CalendarPanel(onClose: _close),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

enum _Mode { weekly, monthly }

class _CalendarPanel extends ConsumerStatefulWidget {
  const _CalendarPanel({required this.onClose});

  final VoidCallback onClose;

  @override
  ConsumerState<_CalendarPanel> createState() => _CalendarPanelState();
}

class _CalendarPanelState extends ConsumerState<_CalendarPanel> {
  _Mode _mode = _Mode.weekly;
  late DateTime _selected = _dayOf(DateTime.now());
  late DateTime _weekStart = _mondayOf(_selected);
  late DateTime _month = DateTime(_selected.year, _selected.month);

  static DateTime _dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

  static DateTime _mondayOf(DateTime day) =>
      DateTime(day.year, day.month, day.day - (day.weekday - 1));

  void _select(DateTime day) => setState(() => _selected = day);

  void _step(int direction) {
    setState(() {
      if (_mode == _Mode.weekly) {
        _weekStart = DateTime(
          _weekStart.year,
          _weekStart.month,
          _weekStart.day + 7 * direction,
        );
      } else {
        _month = DateTime(_month.year, _month.month + direction);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final spentByDay = <DateTime, int>{};
    for (final t
        in ref.watch(spaceTransactionsProvider).value ??
            const <LocalTransaction>[]) {
      if (!isDebit(t)) continue;
      final day = _dayOf(t.occurredAt.toLocal());
      spentByDay[day] = (spentByDay[day] ?? 0) + t.amountPaise;
    }
    final selectedSpend = spentByDay[_selected] ?? 0;
    final heading = _mode == _Mode.weekly ? _weekStart : _month;

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surfaceHigh.withValues(alpha: 0.96),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.glassBorder),
            boxShadow: [
              BoxShadow(
                color: AppColors.background.withValues(alpha: 0.8),
                blurRadius: 55,
                offset: const Offset(0, 20),
              ),
            ],
          ),
          child: Material(
            type: MaterialType.transparency,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _ModeSwitch(
                    mode: _mode,
                    onChanged: (mode) => setState(() => _mode = mode),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(3, 20, 3, 16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('SPENDING CALENDAR', style: AppText.label),
                              const SizedBox(height: 5),
                              Text(
                                DateFormat('MMMM yyyy').format(heading),
                                style: const TextStyle(
                                  fontSize: 25,
                                  fontWeight: FontWeight(750),
                                  height: 1.1,
                                ),
                              ),
                            ],
                          ),
                        ),
                        _ArrowButton(
                          icon: Lucide.chevronLeft,
                          label: _mode == _Mode.weekly
                              ? 'Previous week'
                              : 'Previous month',
                          onPressed: () => _step(-1),
                        ),
                        const SizedBox(width: 2),
                        _ArrowButton(
                          icon: Lucide.chevronRight,
                          label: _mode == _Mode.weekly
                              ? 'Next week'
                              : 'Next month',
                          onPressed: () => _step(1),
                        ),
                      ],
                    ),
                  ),
                  if (_mode == _Mode.weekly)
                    _WeekStrip(
                      start: _weekStart,
                      selected: _selected,
                      spentByDay: spentByDay,
                      onSelect: _select,
                    )
                  else
                    _MonthGrid(
                      month: _month,
                      selected: _selected,
                      spentByDay: spentByDay,
                      onSelect: _select,
                    ),
                  const SizedBox(height: 17),
                  Container(
                    padding: const EdgeInsets.only(top: 13),
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(color: AppColors.glassBorder),
                      ),
                    ),
                    child: Row(
                      children: [
                        LucideIcon(
                          Lucide.calendarDays,
                          size: 15,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            DateFormat('EEEE, d MMMM yyyy').format(_selected),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.quiet,
                              fontSize: 11,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (selectedSpend == 0)
                          Text(
                            'No spending',
                            style: TextStyle(
                              color: AppColors.mutedForeground,
                              fontSize: 11,
                            ),
                          )
                        else
                          CompactButton(
                            label: '${formatAmount(selectedSpend)} · VIEW',
                            filled: false,
                            onPressed: () {
                              final navigator = Navigator.of(context);
                              widget.onClose();
                              navigator.push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      MonthTransactionsScreen(day: _selected),
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Weekly / Monthly, as a lime-thumbed pill (`.calendar-mode`).
class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.mode, required this.onChanged});

  final _Mode mode;
  final ValueChanged<_Mode> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Row(
        children: [
          for (final (index, option) in _Mode.values.indexed) ...[
            if (index > 0) const SizedBox(width: 3),
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(option),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  height: 31,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: option == mode
                        ? AppColors.primary
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    option == _Mode.weekly ? 'Weekly' : 'Monthly',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: option == mode
                          ? AppColors.onPrimary
                          : AppColors.mutedForeground,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ArrowButton extends StatelessWidget {
  const _ArrowButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final Lucide icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: InkResponse(
        onTap: onPressed,
        radius: 20,
        child: SizedBox.square(
          dimension: 36,
          child: Center(
            child: LucideIcon(icon, size: 17, color: AppColors.foreground),
          ),
        ),
      ),
    );
  }
}

/// Seven tall day buttons, Monday first (`.calendar-week`). A lime dot
/// under a date marks a day with spending.
class _WeekStrip extends StatelessWidget {
  const _WeekStrip({
    required this.start,
    required this.selected,
    required this.spentByDay,
    required this.onSelect,
  });

  final DateTime start;
  final DateTime selected;
  final Map<DateTime, int> spentByDay;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final weekday = DateFormat('EEE');
    return Row(
      children: [
        for (var i = 0; i < 7; i++) ...[
          if (i > 0) const SizedBox(width: 3),
          Expanded(
            child: Builder(
              builder: (context) {
                final day = DateTime(start.year, start.month, start.day + i);
                final isSelected = day == selected;
                final ink = isSelected
                    ? AppColors.onPrimary
                    : AppColors.foreground;
                return GestureDetector(
                  onTap: () => onSelect(day),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    height: 65,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.primary
                          : AppColors.foreground.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          weekday.format(day).toUpperCase(),
                          style: AppText.monoBold(
                            9,
                            color: isSelected
                                ? AppColors.onPrimary
                                : AppColors.mutedForeground,
                          ),
                        ),
                        const SizedBox(height: 9),
                        Text(
                          '${day.day}',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: ink,
                          ),
                        ),
                        const SizedBox(height: 3),
                        _SpendDot(
                          visible: (spentByDay[day] ?? 0) > 0,
                          color: isSelected
                              ? AppColors.onPrimary
                              : AppColors.primary,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

/// A month of days, Monday first, with today ringed and the chosen day
/// filled lime.
class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.month,
    required this.selected,
    required this.spentByDay,
    required this.onSelect,
  });

  final DateTime month;
  final DateTime selected;
  final Map<DateTime, int> spentByDay;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final leading = DateTime(month.year, month.month).weekday - 1;
    final days = DateTime(month.year, month.month + 1, 0).day;
    final cells = [
      for (var i = 0; i < leading; i++) null,
      for (var d = 1; d <= days; d++) DateTime(month.year, month.month, d),
    ];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }

    return Column(
      children: [
        Row(
          children: [
            for (final name in const ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'])
              Expanded(
                child: Center(child: Text(name, style: AppText.monoBold(9))),
              ),
          ],
        ),
        const SizedBox(height: 8),
        for (var row = 0; row < cells.length ~/ 7; row++)
          Row(
            children: [
              for (final day in cells.sublist(row * 7, row * 7 + 7))
                Expanded(
                  child: day == null
                      ? const SizedBox(height: 38)
                      : GestureDetector(
                          onTap: () => onSelect(day),
                          child: SizedBox(
                            height: 38,
                            child: Center(
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: day == selected
                                      ? AppColors.primary
                                      : Colors.transparent,
                                  border: day == today && day != selected
                                      ? Border.all(color: AppColors.limeDim)
                                      : null,
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      '${day.day}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: day == selected
                                            ? AppColors.onPrimary
                                            : AppColors.foreground,
                                      ),
                                    ),
                                    _SpendDot(
                                      visible: (spentByDay[day] ?? 0) > 0,
                                      color: day == selected
                                          ? AppColors.onPrimary
                                          : AppColors.primary,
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
      ],
    );
  }
}

class _SpendDot extends StatelessWidget {
  const _SpendDot({required this.visible, required this.color});

  final bool visible;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 4,
      height: 4,
      decoration: BoxDecoration(
        color: visible ? color : Colors.transparent,
        shape: BoxShape.circle,
      ),
    );
  }
}
