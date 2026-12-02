import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;

import '../../core/theme/app_text.dart';
import '../../core/theme/exsy_palette.dart';
import '../../core/widgets/ambient.dart';
import '../../core/widgets/area_chart.dart';
import '../../core/widgets/lucide_icon.dart';
import '../../core/widgets/mesh_card.dart';
import '../../core/widgets/on_sight.dart';
import '../../core/widgets/parts.dart';
import '../../data/app_providers.dart';
import '../../data/local/app_database.dart';
import '../../data/transactions/home_numbers.dart';
import '../spaces/space_switcher.dart';
import '../transactions/category_style.dart';
import '../transactions/transaction_display.dart';

const _ease = Cubic(0.2, 0.8, 0.2, 1);

TextStyle _display(
  double size, {
  FontWeight weight = FontWeight.w600,
  double spacing = 0,
  double? height,
  Color? color,
}) => TextStyle(
  fontFamily: AppText.display,
  fontSize: size,
  fontWeight: weight,
  letterSpacing: size * spacing,
  height: height,
  color: color,
  fontFeatures: const [FontFeature.tabularFigures()],
);

TextStyle _body(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color? color,
  double? height,
  double spacing = 0,
}) => TextStyle(
  fontFamily: AppText.sans,
  fontSize: size,
  fontWeight: weight,
  color: color,
  height: height,
  letterSpacing: size * spacing,
);

/// Small uppercase label, tracked out ("LAST 7 DAYS").
TextStyle eyebrowStyle(ExsyPalette p, {double size = 10.5}) => _body(
  size,
  weight: FontWeight.w600,
  color: p.muted,
  height: 1,
  spacing: 0.14,
);

/// The first name to greet: "A Test User" → "Mohammed", skipping
/// initials; "SHAJITH" → "Shajith".
String? firstName(String? full) {
  if (full == null) return null;
  for (final word in full.trim().split(RegExp(r'\s+'))) {
    final w = word.replaceAll('.', '');
    if (w.length < 2) continue;
    return w == w.toUpperCase() ? w[0] + w.substring(1).toLowerCase() : w;
  }
  return null;
}

/// Date, the space pill, and "Good evening, Shajith." with the name in the
/// gold shine.
class HomeGreeting extends ConsumerWidget {
  const HomeGreeting({super.key, required this.now});

  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final name = firstName(ref.watch(accountNameProvider).value);
    final part = now.hour < 12
        ? 'morning'
        : (now.hour < 17 ? 'afternoon' : 'evening');
    final style = _display(
      32,
      weight: FontWeight.w500,
      spacing: -0.025,
      height: 1.08,
      color: p.text,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 0, 2, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  DateFormat('EEEE, d MMMM').format(now).toUpperCase(),
                  style: eyebrowStyle(p),
                ),
              ),
              const SpacePill(),
            ],
          ),
          const SizedBox(height: 14),
          Text.rich(
            TextSpan(
              style: style,
              children: [
                TextSpan(text: name == null ? 'Good $part.' : 'Good $part, '),
                if (name != null) ...[
                  WidgetSpan(
                    alignment: PlaceholderAlignment.baseline,
                    baseline: TextBaseline.alphabetic,
                    child: GoldShineText(name, style: style),
                  ),
                  const TextSpan(text: '.'),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A banner that needs the user (`.attention`): a glowing dot, what it's
/// about, and one white pill button.
class AttentionBanner extends StatelessWidget {
  const AttentionBanner({
    super.key,
    required this.title,
    required this.detail,
    required this.action,
    required this.onPressed,
  });

  final String title;
  final String detail;
  final String action;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GestureDetector(
        onTap: onPressed,
        child: Container(
          padding: const EdgeInsets.fromLTRB(15, 11, 11, 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: p.line),
            color: p.surface,
            gradient: RadialGradient(
              center: Alignment.centerLeft,
              radius: 1.1,
              colors: [
                ExsyPalette.leafDeep.withValues(alpha: p.isDark ? 0.3 : 0.14),
                p.surface,
              ],
              stops: const [0, 0.7],
            ),
            boxShadow: p.cardShadow,
          ),
          child: Row(
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [p.gold[0], p.gold[1], p.gold[2]],
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x99C9DB4A),
                      blurRadius: 14,
                      spreadRadius: 2,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: _body(
                        14,
                        weight: FontWeight.w600,
                        color: p.text,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _body(12, color: p.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              PillButton(label: action, onPressed: onPressed),
            ],
          ),
        ),
      ),
    );
  }
}

/// The white pill button (`.btn-white`), or its outlined twin when
/// [ghost].
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.ghost = false,
    this.height = 34,
  });

  final String label;
  final VoidCallback? onPressed;
  final Lucide? icon;
  final bool ghost;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = ghost ? p.text : p.pillFg;
    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: onPressed,
        child: Container(
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: ghost ? null : p.pillBg,
            borderRadius: BorderRadius.circular(999),
            border: ghost ? Border.all(color: p.line2) : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                LucideIcon(icon!, size: 15, color: fg),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: _body(13, weight: FontWeight.w600, color: fg, height: 1),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "₹4,290" big and white with a small raised ₹, counting up from zero the
/// first time it shows.
class _HeroAmount extends StatelessWidget {
  const _HeroAmount({required this.paise});

  static bool _played = false;

  final int paise;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final number = NumberFormat.decimalPattern('en_IN');
    const shadow = [
      Shadow(color: Color(0x38000000), blurRadius: 30, offset: Offset(0, 8)),
    ];
    // Counts up the first time only; coming back to Home just shows it.
    final first = !_played && !reduce;
    _played = true;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: first ? 0 : paise / 100, end: paise / 100),
      duration: reduce ? Duration.zero : const Duration(milliseconds: 1100),
      curve: Curves.easeOutCubic,
      builder: (context, rupees, _) => Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 4, top: 6),
            child: Text(
              '₹',
              style: _display(
                29,
                weight: FontWeight.w500,
                color: Colors.white.withValues(alpha: 0.9),
              ).copyWith(shadows: shadow),
            ),
          ),
          Text(
            number.format(rupees.round()),
            maxLines: 1,
            style: _display(
              60,
              spacing: -0.04,
              height: 1,
              color: Colors.white,
            ).copyWith(shadows: shadow),
          ),
        ],
      ),
    );
  }
}

/// A change against a period before: "↘ 26% vs Oct".
String changeText(double change, String against) =>
    '${(change.abs() * 100).round()}% $against';

/// Home's spending card (`.hero`): a notched coloured panel - the month in
/// a tab cut into its top, "Day 4 of 30" in one cut into its bottom, the
/// calendar in a tab on its side - over the month's numbers.
class HeroSpendCard extends ConsumerWidget {
  const HeroSpendCard({
    super.key,
    required this.numbers,
    required this.onOpenMonth,
    required this.onOpenCalendar,
  });

  final HomeNumbers numbers;
  final VoidCallback onOpenMonth;
  final ValueChanged<Rect> onOpenCalendar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final space = ref.watch(currentSpaceProvider);
    final accounts = [
      for (final a
          in ref.watch(bankAccountsProvider).value ?? const <BankAccount>[])
        if (space != null && a.spaceId == space.id && !a.pending) a,
    ];
    final month = DateFormat('MMMM').format(numbers.month);
    final lastMonth = DateFormat('MMM')
        .format(DateTime(numbers.month.year, numbers.month.month - 1));
    final change = numbers.changeVsLastMonth;
    final payments =
        '${numbers.paymentCount} payment${numbers.paymentCount == 1 ? '' : 's'}';

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(34),
        border: Border.all(color: p.line),
        boxShadow: p.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 226,
            child: LayoutBuilder(
              builder: (context, box) => Stack(
                children: [
                  Positioned.fill(
                    child: MeshCard(
                      colors: p.meshes.hero,
                      layout: MeshLayout.hero,
                      radius: 27,
                      border: false,
                    ),
                  ),
                  Positioned(
                    left: 20,
                    top: 58,
                    width: box.maxWidth - 20 - 66,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'SPENT SO FAR',
                              style: _body(
                                10.5,
                                weight: FontWeight.w600,
                                color: Colors.white.withValues(alpha: 0.82),
                                spacing: 0.13,
                                height: 1,
                              ),
                            ),
                            if (change != null) ...[
                              const SizedBox(width: 8),
                              _FrostChip(
                                icon: change <= 0
                                    ? Lucide.trendingDown
                                    : Lucide.trendingUp,
                                text: changeText(change, 'vs $lastMonth'),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 12),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: _HeroAmount(paise: numbers.spentPaise),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: _Notch(label: month, colour: p.text),
                    ),
                  ),
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: _Notch(
                        label:
                            'Day ${numbers.dayOfMonth} of ${numbers.daysInMonth}',
                        colour: p.quiet,
                        flip: true,
                      ),
                    ),
                  ),
                  Positioned(
                    right: 0,
                    top: (226 - 54) / 2,
                    child: _SideTab(onTap: onOpenCalendar),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 16, 10, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '$month so far',
                        style: _display(
                          20,
                          spacing: -0.015,
                          height: 1.2,
                          color: p.text,
                        ),
                      ),
                    ),
                    _CircleLink(
                      onTap: onOpenMonth,
                      label: "This month's payments",
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    if (accounts.isNotEmpty) ...[
                      _BankBadge(bank: accounts.first.bank),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Text(
                        accounts.isEmpty
                            ? payments
                            : '${accounts.first.bank} ••${accounts.first.digits}'
                                  '${accounts.length > 1 ? ' +${accounts.length - 1}' : ''} · $payments',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _body(13, color: p.quiet),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _StatPanel(numbers: numbers),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FrostChip extends StatelessWidget {
  const _FrostChip({required this.icon, required this.text});

  final Lucide icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return FrostedPanel(
      radius: 999,
      blur: 8,
      edge: null,
      tint: const Color(0x520D2410),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          LucideIcon(icon, size: 13, color: Colors.white),
          const SizedBox(width: 4),
          Text(
            text,
            style: _body(
              11,
              weight: FontWeight.w600,
              color: Colors.white,
              height: 1,
            ),
          ),
        ],
      ),
    );
  }
}

/// A tab cut into the coloured panel, in the card's own colour.
class _Notch extends StatelessWidget {
  const _Notch({required this.label, required this.colour, this.flip = false});

  final String label;
  final Color colour;
  final bool flip;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 156,
      height: 32,
      child: CustomPaint(
        painter: _NotchPainter(context.palette.surface, flip),
        child: Center(
          child: Text(
            label,
            style: _body(
              12,
              weight: FontWeight.w600,
              color: colour,
              height: 1,
              spacing: 0.02,
            ),
          ),
        ),
      ),
    );
  }
}

class _NotchPainter extends CustomPainter {
  _NotchPainter(this.colour, this.flip);

  final Color colour;
  final bool flip;

  @override
  void paint(Canvas canvas, Size size) {
    if (flip) {
      canvas.translate(0, size.height);
      canvas.scale(1, -1);
    }
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(156, 0)
      ..cubicTo(146, 0, 141.5, 3, 138, 9.5)
      ..lineTo(130, 24)
      ..cubicTo(127, 29.5, 122.5, 32, 116, 32)
      ..lineTo(40, 32)
      ..cubicTo(33.5, 32, 29, 29.5, 26, 24)
      ..lineTo(18, 9.5)
      ..cubicTo(14.5, 3, 10, 0, 0, 0)
      ..close();
    canvas.drawPath(path, Paint()..color = colour);
  }

  @override
  bool shouldRepaint(_NotchPainter old) =>
      old.colour != colour || old.flip != flip;
}

/// The calendar tab on the panel's right edge, framed in the card's colour.
class _SideTab extends StatelessWidget {
  const _SideTab({required this.onTap});

  final ValueChanged<Rect> onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      label: 'Spending calendar',
      child: GestureDetector(
        onTap: () {
          final box = context.findRenderObject() as RenderBox?;
          if (box != null) onTap(box.localToGlobal(Offset.zero) & box.size);
        },
        child: Container(
          width: 52,
          height: 54,
          padding: const EdgeInsets.fromLTRB(6, 6, 0, 6),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: const BorderRadius.horizontal(
              left: Radius.circular(20),
            ),
          ),
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(14),
              ),
              gradient: p.isDark
                  ? LinearGradient(
                      colors: p.gold,
                      stops: const [0, 0.3, 0.58, 1],
                      transform: const GradientRotation(0.44),
                    )
                  : const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFFC9DB5A),
                        ExsyPalette.leaf,
                        ExsyPalette.leafDeep,
                      ],
                      stops: [0, 0.48, 1],
                    ),
            ),
            child: LucideIcon(
              Lucide.calendarDays,
              size: 20,
              color: p.isDark ? ExsyPalette.inkGold : Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}

class _CircleLink extends StatelessWidget {
  const _CircleLink({required this.onTap, required this.label});

  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: p.surface2, shape: BoxShape.circle),
          child: Center(
            child: LucideIcon(Lucide.arrowUpRight, size: 18, color: p.text),
          ),
        ),
      ),
    );
  }
}

/// A bank's short name in a small round badge ("SBI").
class _BankBadge extends StatelessWidget {
  const _BankBadge({required this.bank});

  final String bank;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final short = bank.split(' ').first.toUpperCase();
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(color: p.pillBg, shape: BoxShape.circle),
      child: Center(
        child: Text(
          short.length > 4 ? short.substring(0, 4) : short,
          style: _body(
            8.5,
            weight: FontWeight.w700,
            color: p.pillFg,
            height: 1,
            spacing: 0.02,
          ),
        ),
      ),
    );
  }
}

class _StatPanel extends StatelessWidget {
  const _StatPanel({required this.numbers});

  final HomeNumbers numbers;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final key = _body(12, color: p.muted);
    final value = _display(19, height: 1, color: p.text);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: p.surface2,
        borderRadius: BorderRadius.circular(22),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Daily average', style: key),
                  const SizedBox(height: 8),
                  Text(formatRupees(numbers.dailyAveragePaise), style: value),
                ],
              ),
            ),
            Container(width: 1, color: p.line2),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Out · In', style: key),
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      children: [
                        const _Dot(
                          colours: [
                            ExsyPalette.leafLight,
                            ExsyPalette.leafDeep,
                          ],
                          ring: Color(0x38215817),
                        ),
                        const SizedBox(width: 7),
                        Text(shortRupees(numbers.spentPaise), style: value),
                        const SizedBox(width: 7),
                        Container(width: 1, height: 16, color: p.line2),
                        const SizedBox(width: 7),
                        Text(shortRupees(numbers.receivedPaise), style: value),
                        const SizedBox(width: 7),
                        _Dot(
                          colours: [p.gold[0], p.gold[1], p.gold[2]],
                          ring: const Color(0x38C9DB4A),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.colours, required this.ring});

  final List<Color> colours;
  final Color ring;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 10,
      height: 10,
      margin: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colours,
        ),
        boxShadow: [BoxShadow(color: ring, spreadRadius: 3)],
      ),
    );
  }
}

/// The swipeable insight cards under the spending card: forest, gold,
/// pearl, each saying one thing about the last seven days.
class InsightStrip extends ConsumerWidget {
  const InsightStrip({super.key, required this.insights, required this.now});

  final List<WeekInsight> insights;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (insights.isEmpty) return const SizedBox.shrink();
    final p = context.palette;
    final categories = {
      for (final c
          in ref.watch(categoriesStreamProvider).value ??
              const <LocalCategory>[])
        c.id: c,
    };
    final aliases =
        ref.watch(merchantAliasesProvider).value ?? const <String, String>{};
    final tones = [p.meshes.forest, p.meshes.gold, p.meshes.pearl];
    final screen = MediaQuery.sizeOf(context).width;
    const side = 14.0;
    final cardWidth = (screen - 2 * side) * 0.76;

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: SizedBox(
        height: 128,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: side),
          physics: _SnapPhysics(itemExtent: cardWidth + 10),
          clipBehavior: Clip.none,
          itemCount: insights.length,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (context, i) {
            final (text, note, icon) = _describe(
              insights[i],
              categories,
              aliases,
            );
            final colors = tones[i % tones.length];
            return SizedBox(
              width: cardWidth,
              child: MeshCard(
                colors: colors,
                radius: 26,
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      text,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: _display(
                        17,
                        spacing: -0.01,
                        height: 1.22,
                        color: colors.onCard,
                      ),
                    ),
                    Opacity(
                      opacity: 0.8,
                      child: Row(
                        children: [
                          LucideIcon(icon, size: 14, color: colors.onCard),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              note,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _body(
                                12,
                                weight: FontWeight.w500,
                                color: colors.onCard,
                                height: 1,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  (String, String, Lucide) _describe(
    WeekInsight insight,
    Map<String, LocalCategory> categories,
    Map<String, String> aliases,
  ) {
    switch (insight) {
      case CategoryWeekChange():
        final label = CategoryStyle.of(categories[insight.categoryId]).label;
        final verb = const {'Groceries', 'Bills', 'Transfers'}.contains(label)
            ? 'are'
            : 'is';
        final down = insight.change < 0;
        final note =
            '${formatRupees(insight.thisWeekPaise)} vs ${formatRupees(insight.lastWeekPaise)} last week';
        final icon = down ? Lucide.trendingDown : Lucide.trendingUp;
        // Past three times last week, a percentage stops meaning much.
        if (insight.change > 3)
          return (
            '$label jumped to ${formatRupees(insight.thisWeekPaise)} this week.',
            note,
            icon,
          );
        return (
          '$label $verb ${down ? 'down' : 'up'} ${(insight.change.abs() * 100).round()}% this week.',
          note,
          icon,
        );
      case LatestMoneyIn(:final transaction):
        final name = needsMerchant(transaction)
            ? 'Someone'
            : displayName(transaction, aliases);
        return (
          '$name sent you ${formatAmount(transaction.amountPaise)} ${_onDay(transaction.occurredAt.toLocal())}.',
          'Money in · ${sourceShortName(transaction)}',
          Lucide.arrowDownLeft,
        );
      case BiggestDay():
        final today = DateTime(now.year, now.month, now.day);
        return (
          insight.day == today
              ? 'Today is your biggest day this week.'
              : '${DateFormat('EEEE').format(insight.day)} was your biggest day this week.',
          '${formatRupees(insight.paise)} across ${insight.count} payment${insight.count == 1 ? '' : 's'}',
          Lucide.calendarDays,
        );
    }
  }

  String _onDay(DateTime at) {
    final day = DateTime(at.year, at.month, at.day);
    final today = DateTime(now.year, now.month, now.day);
    final ago = today.difference(day).inDays;
    if (ago == 0) return 'today';
    if (ago == 1) return 'yesterday';
    return 'on ${DateFormat('EEEE').format(at)}';
  }
}

/// Settles a sideways list on a card's edge.
class _SnapPhysics extends ScrollPhysics {
  const _SnapPhysics({required this.itemExtent, super.parent});

  final double itemExtent;

  @override
  _SnapPhysics applyTo(ScrollPhysics? ancestor) =>
      _SnapPhysics(itemExtent: itemExtent, parent: buildParent(ancestor));

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if ((velocity <= 0 && position.pixels <= position.minScrollExtent) ||
        (velocity >= 0 && position.pixels >= position.maxScrollExtent)) {
      return super.createBallisticSimulation(position, velocity);
    }
    var page = position.pixels / itemExtent;
    page = velocity.abs() > toleranceFor(position).velocity
        ? (velocity > 0 ? page.ceilToDouble() : page.floorToDouble())
        : page.roundToDouble();
    final target = (page * itemExtent).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if ((target - position.pixels).abs() < toleranceFor(position).distance)
      return null;
    return ScrollSpringSimulation(
      spring,
      position.pixels,
      target,
      velocity,
      tolerance: toleranceFor(position),
    );
  }

  @override
  bool get allowImplicitScrolling => false;
}

/// A section's heading: an optional eyebrow, the title, and what sits on
/// its right.
class SectionHead extends StatelessWidget {
  const SectionHead({
    super.key,
    required this.title,
    this.eyebrow,
    this.trailing,
  });

  final String title;
  final String? eyebrow;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 30, 2, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (eyebrow != null) ...[
                  Text(eyebrow!.toUpperCase(), style: eyebrowStyle(p)),
                  const SizedBox(height: 8),
                ],
                Text(
                  title,
                  style: _display(
                    22,
                    spacing: -0.02,
                    height: 1.1,
                    color: p.text,
                  ),
                ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// "See all ↗" - a small outlined pill.
class SeeAllPill extends StatelessWidget {
  const SeeAllPill({super.key, required this.onTap, this.label = 'See all'});

  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 32,
        padding: const EdgeInsets.fromLTRB(13, 0, 10, 0),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: p.line),
          boxShadow: p.cardShadow,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: _body(
                12,
                weight: FontWeight.w600,
                color: p.quiet,
                height: 1,
              ),
            ),
            const SizedBox(width: 4),
            LucideIcon(Lucide.arrowUpRight, size: 15, color: p.quiet),
          ],
        ),
      ),
    );
  }
}

/// A plain card (`.card`): the surface, a hairline edge, round corners.
class GlanceCard extends StatelessWidget {
  const GlanceCard({
    super.key,
    required this.child,
    this.radius = 30,
    this.padding = const EdgeInsets.all(18),
    this.glows = const [],
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;

  /// Soft colour washes behind the content.
  final List<Glow> glows;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: p.line),
        boxShadow: p.cardShadow,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: CustomPaint(
          painter: glows.isEmpty ? null : _GlowsPainter(glows),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// A soft elliptical wash: centred at [centre] (a fraction of the card),
/// [size] fractions of its width and height across, fading from [colour].
class Glow {
  const Glow({
    required this.centre,
    required this.size,
    required this.colour,
    this.stop = 1,
  });

  final Offset centre;
  final Size size;
  final Color colour;

  /// Where it has faded out, from 0 (centre) to 1 (edge).
  final double stop;
}

class _GlowsPainter extends CustomPainter {
  _GlowsPainter(this.glows);

  final List<Glow> glows;

  @override
  void paint(Canvas canvas, Size size) {
    for (final g in glows) {
      final centre = Offset(
        g.centre.dx * size.width,
        g.centre.dy * size.height,
      );
      final rx = g.size.width * size.width / 2;
      final ry = g.size.height * size.height / 2;
      canvas.save();
      canvas.translate(centre.dx, centre.dy);
      canvas.scale(1, ry / rx);
      canvas.drawCircle(
        Offset.zero,
        rx,
        Paint()
          ..shader = RadialGradient(
            colors: [g.colour, g.colour.withValues(alpha: 0)],
            stops: [0, g.stop],
          ).createShader(Rect.fromCircle(center: Offset.zero, radius: rx)),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_GlowsPainter old) => old.glows != glows;
}

/// D / W / M.
class PeriodSwitch extends StatelessWidget {
  const PeriodSwitch({super.key, required this.value, required this.onChanged});

  final GlancePeriod value;
  final ValueChanged<GlancePeriod> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: p.line),
        boxShadow: p.cardShadow,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (period, label) in const [
            (GlancePeriod.day, 'D'),
            (GlancePeriod.week, 'W'),
            (GlancePeriod.month, 'M'),
          ])
            Semantics(
              button: true,
              selected: period == value,
              label: switch (period) {
                GlancePeriod.day => 'Today',
                GlancePeriod.week => 'This week',
                GlancePeriod.month => 'By month',
              },
              excludeSemantics: true,
              child: GestureDetector(
                onTap: () => onChanged(period),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  width: 34,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: period == value
                        ? p.pillBg
                        : p.pillBg.withValues(alpha: 0),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    label,
                    style: _body(
                      12,
                      weight: FontWeight.w600,
                      color: period == value ? p.pillFg : p.muted,
                      height: 1,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The green chip saying how a figure compares: "↘ 18% vs last week".
class DeltaChip extends StatelessWidget {
  const DeltaChip({super.key, required this.change, required this.against});

  final double change;
  final String against;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: const LinearGradient(
          colors: [Color(0x333B901A), Color(0x1F215817)],
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          LucideIcon(
            change <= 0 ? Lucide.trendingDown : Lucide.trendingUp,
            size: 14,
            color: p.highlight,
          ),
          const SizedBox(width: 4),
          Text(
            changeText(change, against),
            style: _body(
              12,
              weight: FontWeight.w600,
              color: p.highlight,
              height: 1,
            ),
          ),
        ],
      ),
    );
  }
}

/// "At a glance": the chosen period's total and the area chart, with its
/// bubble on today (or now, or this month) to begin with.
class PeriodCard extends StatefulWidget {
  const PeriodCard({super.key, required this.series});

  final PeriodSeries series;

  @override
  State<PeriodCard> createState() => _PeriodCardState();
}

class _PeriodCardState extends State<PeriodCard> {
  late int _selected = widget.series.selected;

  @override
  void didUpdateWidget(PeriodCard old) {
    super.didUpdateWidget(old);
    if (old.series.labels.length != widget.series.labels.length ||
        old.series.unit != widget.series.unit) {
      _selected = widget.series.selected;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = widget.series;
    final top = niceMax(s.values.fold(0, math.max), floor: 10000);
    final selected = _selected.clamp(0, s.values.length - 1);
    return GlanceCard(
      padding: EdgeInsets.zero,
      glows: [
        Glow(
          centre: const Offset(0.2, 1.05),
          size: const Size(0.85, 0.9),
          colour: ExsyPalette.leaf.withValues(alpha: p.isDark ? 0.5 : 0.2),
        ),
        Glow(
          centre: const Offset(0.95, -0.05),
          size: const Size(0.75, 0.8),
          colour: ExsyPalette.leafDeep.withValues(
            alpha: p.isDark ? 0.16 : 0.08,
          ),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Amount(
                        NumberFormat.decimalPattern('en_IN')
                            .format((s.totalPaise / 100).round()),
                      ),
                      const SizedBox(height: 6),
                      Text(s.unit, style: _body(13, color: p.muted)),
                    ],
                  ),
                ),
                if (s.change != null)
                  DeltaChip(change: s.change!, against: s.compareLabel),
              ],
            ),
          ),
          const SizedBox(height: 14),
          OnSight(id: 'home.period.${s.unit}', 
            builder: (context, seen) => AreaChart(
              labels: s.labels,
              values: [for (final v in s.values) v.toDouble()],
              max: top.toDouble(),
              selected: selected,
              drawn: seen,
              onPick: (i) => setState(() => _selected = i),
              tipText: (i) =>
                  '${formatRupees(s.values[i])}${i == s.selected ? ' ${s.selectedSuffix}' : ''}',
            ),
          ),
          const SizedBox(height: 18),
        ],
      ),
    );
  }
}

/// "Spending pace": a day's spending this month on an arc, last month's
/// marked on it, and where the month ends at this rate.
class PaceCard extends StatelessWidget {
  const PaceCard({super.key, required this.pace});

  final PaceNumbers pace;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final accent = p.isDark ? const Color(0xFFB7CC3E) : const Color(0xFF4F6A10);
    final lastName = DateFormat('MMM').format(pace.lastMonth).toUpperCase();
    final foot = _display(
      12,
      weight: FontWeight.w700,
      spacing: 0.04,
      height: 1,
      color: accent,
    );
    return GlanceCard(
      glows: [
        Glow(
          centre: const Offset(0.78, 0),
          size: const Size(2.6, 2.4),
          colour: ExsyPalette.leafDeep.withValues(alpha: p.isDark ? 0.55 : 0.3),
          stop: 0.72,
        ),
        Glow(
          centre: const Offset(0, 1),
          size: const Size(1.8, 2.2),
          colour: ExsyPalette.leaf.withValues(alpha: p.isDark ? 0.28 : 0.14),
          stop: 0.65,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Amount(
                      NumberFormat.decimalPattern('en_IN')
                          .format((pace.dailyPaise / 100).round()),
                    ),
                    const SizedBox(height: 6),
                    Text('a day, this month', style: _body(13, color: p.muted)),
                  ],
                ),
              ),
              Text(
                'SPENDING\nPACE',
                textAlign: TextAlign.right,
                style: _display(
                  17,
                  weight: FontWeight.w700,
                  height: 1.05,
                  color: accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          OnSight(id: 'home.pace', 
            builder: (context, seen) => TweenAnimationBuilder<double>(
              tween: Tween(
                end: seen ? pace.dailyPaise / pace.gaugeMaxPaise : 0,
              ),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 1300),
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => AspectRatio(
                aspectRatio: 320 / 96,
                child: CustomPaint(
                  painter: _ArcPainter(
                    value: v.clamp(0.0, 1.0),
                    mark: pace.lastMonthDailyPaise == null
                        ? null
                        : (pace.lastMonthDailyPaise! / pace.gaugeMaxPaise)
                              .clamp(0.0, 1.0),
                    markLabel: lastName,
                    palette: p,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  'ON PACE FOR ₹${shortRupees(pace.projectedPaise).toUpperCase()}',
                  style: foot,
                ),
              ),
              if (pace.lastMonthDailyPaise != null)
                Text(
                  '$lastName ${formatRupees(pace.lastMonthDailyPaise!)} A DAY',
                  style: foot.copyWith(color: p.muted),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ArcPainter extends CustomPainter {
  _ArcPainter({
    required this.value,
    required this.mark,
    required this.markLabel,
    required this.palette,
  });

  final double value;
  final double? mark;
  final String markLabel;
  final ExsyPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 320;
    canvas.scale(s);
    final arc = Path()
      ..moveTo(12, 76)
      ..quadraticBezierTo(160, 8, 308, 80);
    final metric = arc.computeMetrics().first;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(arc, stroke..color = palette.track);
    if (value > 0) {
      canvas.drawPath(
        metric.extractPath(0, metric.length * value),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 10
          ..strokeCap = StrokeCap.round
          ..shader = const LinearGradient(
            colors: [Color(0x598CAE24), Color(0xFFC9DB4A), Color(0xFFF0F7B8)],
            stops: [0, 0.55, 1],
          ).createShader(const Rect.fromLTWH(12, 0, 178, 96)),
      );
    }
    final mark = this.mark;
    if (mark != null) {
      final at = metric.getTangentForOffset(metric.length * mark)!.position;
      canvas.drawLine(
        Offset(at.dx, at.dy - 13),
        Offset(at.dx, at.dy + 13),
        Paint()
          ..color = palette.text.withValues(alpha: palette.isDark ? 0.55 : 0.45)
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: markLabel,
          style: _body(
            9,
            weight: FontWeight.w600,
            color: palette.muted,
            height: 1,
          ).copyWith(letterSpacing: 1),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        Offset(at.dx - tp.width / 2, at.dy - 19 - tp.height + 2),
      );
    }
    final knob = metric.getTangentForOffset(metric.length * value)!.position;
    canvas.drawCircle(
      knob,
      8.5,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.7)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawCircle(knob, 8.5, Paint()..color = Colors.white);
    if (!palette.isDark) {
      canvas.drawCircle(
        knob,
        8.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = ExsyPalette.leafDeep,
      );
    }
  }

  @override
  bool shouldRepaint(_ArcPainter old) =>
      old.value != value || old.mark != mark || old.palette != palette;
}

/// "Where it went": this month's biggest categories as a ring that sweeps
/// in, the top one's share in the middle.
class WhereItWentCard extends ConsumerWidget {
  const WhereItWentCard({super.key, required this.slices});

  final List<RingSlice> slices;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final categories = {
      for (final c
          in ref.watch(categoriesStreamProvider).value ??
              const <LocalCategory>[])
        c.id: c,
    };
    String label(RingSlice s) => s.others
        ? 'Others'
        : (s.categoryId == null
              ? 'Other'
              : CategoryStyle.of(categories[s.categoryId]).label);
    List<Color> colours(RingSlice s) => s.others || s.categoryId == null
        ? p.categories.fallback
        : p.categories.of(categories[s.categoryId]?.name);

    return GlanceCard(
      radius: 28,
      padding: const EdgeInsets.all(16),
      child: SizedBox(
        height: 206,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('WHERE IT WENT', style: eyebrowStyle(p, size: 10)),
            const SizedBox(height: 12),
            SizedBox(
              height: 104,
              child: OnSight(id: 'home.ring', 
                builder: (context, seen) => TweenAnimationBuilder<double>(
                  tween: Tween(end: seen ? 1 : 0),
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 1300),
                  curve: _ease,
                  builder: (context, reveal, _) => Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox.square(
                        dimension: 104,
                        child: CustomPaint(
                          painter: _RingPainter(
                            slices: [
                              for (final s in slices) (s.fraction, colours(s)),
                            ],
                            reveal: reveal,
                            track: p.text.withValues(alpha: 0.05),
                          ),
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            slices.isEmpty
                                ? '–'
                                : '${(slices.first.fraction * 100).round()}%',
                            style: _display(
                              22,
                              spacing: -0.02,
                              height: 1,
                              color: p.text,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            slices.isEmpty
                                ? 'No spending'
                                : label(slices.first),
                            style: _body(11, color: p.muted),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const Spacer(),
            Wrap(
              runSpacing: 6,
              children: [
                for (final s in slices)
                  SizedBox(
                    width: 64,
                    child: Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(colors: colours(s)),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            label(s),
                            maxLines: 1,
                            overflow: TextOverflow.clip,
                            style: _body(10.5, color: p.quiet, height: 1.1),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.slices,
    required this.reveal,
    required this.track,
  });

  /// Each slice's share of the circle and its two colours.
  final List<(double, List<Color>)> slices;
  final double reveal;
  final Color track;

  static const _gap = 0.016;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    const width = 11.0;
    final radius = size.width / 2 - 3 - width / 2;
    final rect = Rect.fromCircle(center: centre, radius: radius);
    canvas.drawCircle(
      centre,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = track,
    );
    var at = 0.0;
    final gap = slices.length > 1 ? _gap : 0.0;
    for (final (share, colours) in slices) {
      final start = at;
      final end = math.min(at + share - gap, reveal);
      at += share;
      if (end <= start) continue;
      canvas.drawArc(
        rect,
        -math.pi / 2 + start * 2 * math.pi,
        (end - start) * 2 * math.pi,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..shader = SweepGradient(
            startAngle: start * 2 * math.pi,
            endAngle: math.max(start + 0.001, at - gap) * 2 * math.pi,
            colors: colours,
            transform: const GradientRotation(-math.pi / 2),
          ).createShader(rect),
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.reveal != reveal || old.slices != slices || old.track != track;
}

/// "UPI moves": payments this month on a green card, with a soft wave
/// that rises and falls with how many came through UPI on each of the last
/// seven days. The waves drift slowly and a glowing marker pulses on today.
class UpiMovesCard extends StatefulWidget {
  const UpiMovesCard({
    super.key,
    required this.thisMonth,
    required this.today,
    required this.days,
  });

  final int thisMonth;
  final int today;

  /// UPI payments on each of the last seven days, today last.
  final List<int> days;

  @override
  State<UpiMovesCard> createState() => _UpiMovesCardState();
}

class _UpiMovesCardState extends State<UpiMovesCard> with AmbientMotion {
  /// The day the marker is on, 0 (six days ago) to 6 (today).
  int _day = 6;

  static const _first = 0.06;
  static const _span = 0.76;

  void _pick(double x, double width) {
    final i = (((x / width) - _first) / _span * (widget.days.length - 1))
        .round()
        .clamp(0, widget.days.length - 1);
    if (i != _day) setState(() => _day = i);
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final count = widget.days[_day];
    final footer = _day == widget.days.length - 1
        ? '${widget.today} today'
        : '$count on ${DateFormat('EEE').format(DateTime(now.year, now.month, now.day - (widget.days.length - 1 - _day)))}';
    final colors = context.palette.meshes.upi;
    const white = Colors.white;
    return MeshCard(
      colors: colors,
      radius: 28,
      child: SizedBox(
        height: 206,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 110,
              child: LayoutBuilder(
                builder: (context, box) => GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) => _pick(d.localPosition.dx, box.maxWidth),
                  onHorizontalDragStart: (d) =>
                      _pick(d.localPosition.dx, box.maxWidth),
                  onHorizontalDragUpdate: (d) =>
                      _pick(d.localPosition.dx, box.maxWidth),
                  child: OnSight(id: 'home.upi', 
                    builder: (context, seen) => TweenAnimationBuilder<double>(
                      tween: Tween(end: seen ? 1 : 0),
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 1200),
                      curve: const Cubic(0.2, 0.8, 0.2, 1),
                      builder: (context, rise, _) =>
                          TweenAnimationBuilder<double>(
                            tween: Tween(end: _day.toDouble()),
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 450),
                            curve: const Cubic(0.2, 0.8, 0.2, 1),
                            builder: (context, pos, _) => RepaintBoundary(
                              child: CustomPaint(
                                painter: _WavePainter(
                                  days: widget.days,
                                  rise: rise,
                                  pos: pos,
                                  clock: moving ? AmbientClock.instance : null,
                                ),
                              ),
                            ),
                          ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'UPI MOVES',
                          style: _body(
                            10,
                            weight: FontWeight.w600,
                            color: white.withValues(alpha: 0.75),
                            height: 1,
                            spacing: 0.13,
                          ),
                        ),
                      ),
                      const LucideIcon(
                        Lucide.smartphone,
                        size: 18,
                        color: white,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '${widget.thisMonth}',
                    style: _display(
                      40,
                      spacing: -0.035,
                      height: 1,
                      color: white,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'this month',
                    style: _body(13, color: white.withValues(alpha: 0.78)),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 16,
              bottom: 14,
              child: Text(
                footer,
                style: _body(
                  12,
                  weight: FontWeight.w600,
                  color: white,
                  height: 1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter({
    required this.days,
    required this.rise,
    required this.pos,
    this.clock,
  }) : super(repaint: clock);

  final List<int> days;
  final double rise;

  /// Where the marker is, in days (0-6), between days while it slides.
  final double pos;
  final AmbientClock? clock;

  /// A smooth curve through [pts] (Catmull-Rom as cubic Béziers).
  static Path _curve(List<Offset> pts) {
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var k = 0; k < pts.length - 1; k++) {
      final p0 = k > 0 ? pts[k - 1] : pts[k];
      final p1 = pts[k], p2 = pts[k + 1];
      final p3 = k + 2 < pts.length ? pts[k + 2] : p2;
      path.cubicTo(
        p1.dx + (p2.dx - p0.dx) / 6,
        p1.dy + (p2.dy - p0.dy) / 6,
        p2.dx - (p3.dx - p1.dx) / 6,
        p2.dy - (p3.dy - p1.dy) / 6,
        p2.dx,
        p2.dy,
      );
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final t = clock?.seconds ?? 0;
    final peak = math.max(1, days.fold<int>(0, math.max));
    // Each day's height on the wave: busier days sit higher.
    double level(int i, double lift) {
      final k = days[i] / peak;
      final base = h - 30 - lift - k * 46 * rise;
      return base;
    }

    Path wave(double lift, double speed, double phase, double amp) {
      final pts = <Offset>[const Offset(-8, 0)];
      for (var i = 0; i < days.length; i++) {
        final x =
            w *
            (_UpiMovesCardState._first +
                _UpiMovesCardState._span * i / (days.length - 1));
        final drift = math.sin(t * speed + phase + i * 1.3) * amp;
        pts.add(Offset(x, level(i, lift) + drift));
      }
      // Run on past both edges at the same height.
      pts[0] = Offset(-8, pts[1].dy);
      pts.add(Offset(w + 8, pts.last.dy));
      return _curve(pts);
    }

    for (final (lift, speed, phase, amp, alpha) in const [
      (10.0, 0.7, 0.0, 3.5, 0.10),
      (-4.0, 1.0, 2.0, 3.0, 0.16),
    ]) {
      final top = wave(lift, speed, phase, amp);
      canvas.drawPath(
        Path.from(top)
          ..lineTo(w + 8, h)
          ..lineTo(-8, h)
          ..close(),
        Paint()..color = Color.fromRGBO(255, 255, 255, alpha),
      );
    }

    // The marker rides the front wave at today, on a line that fades up.
    final front = wave(-4.0, 1.0, 2.0, 3.0);
    final x =
        w *
        (_UpiMovesCardState._first +
            _UpiMovesCardState._span * pos / (days.length - 1));
    final metric = front.computeMetrics().first;
    var y = h - 40.0;
    for (var d = 0.0; d < metric.length; d += 2) {
      final tangent = metric.getTangentForOffset(d)!;
      if (tangent.position.dx >= x) {
        y = tangent.position.dy;
        break;
      }
    }
    canvas.drawRect(
      Rect.fromLTWH(x - 0.75, 52, 1.5, h - 52),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00FFFFFF), Color(0x99FFFFFF), Color(0x99FFFFFF)],
          stops: [0, 0.3, 1],
        ).createShader(Rect.fromLTWH(x, 52, 1.5, h - 52)),
    );
    final pulse = 0.5 + 0.5 * math.sin(t * 2.6);
    canvas.drawCircle(
      Offset(x, y),
      16 + 4 * pulse,
      Paint()..color = Color.fromRGBO(255, 255, 255, 0.14 + 0.1 * (1 - pulse)),
    );
    canvas.drawCircle(
      Offset(x, y),
      11,
      Paint()..color = const Color(0x40FFFFFF),
    );
    canvas.drawCircle(Offset(x, y), 8, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.days != days ||
      old.rise != rise ||
      old.pos != pos ||
      old.clock != clock;
}
