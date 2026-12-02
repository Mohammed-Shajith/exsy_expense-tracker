import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/exsy_palette.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/dock.dart';
import '../../core/widgets/lucide_icon.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/parts.dart';
import '../../core/widgets/status_bar_scrim.dart';
import '../../core/widgets/toast.dart';
import '../../data/app_providers.dart';
import '../auth/auth_controller.dart';
import '../backup/lock_choice.dart';
import '../capture/capture_access.dart';
import '../cards/cards_tab.dart';
import '../insights/insights_tab.dart';
import '../settings/settings_tab.dart';
import '../setup/setup_screen.dart';
import '../transactions/add_transaction_sheet.dart';
import '../transactions/transaction_display.dart';
import 'home_tab.dart';

enum AppTab {
  home('Home', Lucide.house),
  insights('Insights', Lucide.flame),
  accounts('Accounts', Lucide.landmark),
  settings('Settings', Lucide.settings2);

  const AppTab(this.label, this.icon);

  final String label;
  final Lucide icon;
}

/// The signed-in app: a scrolling page under the exsy header with one of
/// four tabs, and the bottom bar with the + beside it - after first-run
/// setup, which comes first. Also where capture runs - new bank SMS and UPI
/// notifications are read whenever the app opens or comes back to the
/// foreground.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with WidgetsBindingObserver {
  AppTab _tab = AppTab.home;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // After the first frame: scanning updates provider state, which can't
    // happen while this widget is still building.
    WidgetsBinding.instance.addPostFrameCallback((_) => _scan());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // New bank SMS and UPI notifications may have arrived while the app was
    // in the background, and the user may have granted access from
    // Settings and come back.
    if (state == AppLifecycleState.resumed) _scan();
    // Leaving exsy: a change still waiting for its backup goes up now.
    if (state == AppLifecycleState.paused)
      ref.read(backupServiceProvider).flush();
  }

  Future<void> _scan() =>
      ref.read(captureAccessProvider.notifier).refreshAndScan();

  Future<void> _refresh() async {
    await _scan();
    await ref.read(backupServiceProvider).flush();
  }

  void _select(AppTab tab) {
    if (tab == _tab) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
        );
      }
      return;
    }
    setState(() => _tab = tab);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  /// The + adds a payment exsy couldn't capture - cash, say.
  Future<void> _add() async {
    final confirmation = await showAddTransactionSheet(context);
    if (confirmation == null || !mounted) return;
    _select(AppTab.home);
    showToast(context, confirmation);
  }

  @override
  Widget build(BuildContext context) {
    final authStatus = ref.watch(authControllerProvider).status;
    if (authStatus != AuthStatus.signedIn) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    // Setup only reads SMS; once it's done, read what else is waiting.
    ref.listen(setupDoneProvider, (previous, next) {
      if (previous?.value == false && next.value == true) _scan();
    });
    // A new user picks how their backup is locked, first.
    final lock = ref.watch(backupLockProvider);
    if (lock.isLoading) return const Scaffold();
    if (lock.value == null) return const LockChoiceScreen();
    final setupDone = ref.watch(setupDoneProvider).value;
    if (setupDone == null) return const Scaffold();
    if (!setupDone) return const SetupScreen();

    final media = MediaQuery.of(context);
    final compact = media.size.width <= 360;
    final bottomInset = media.padding.bottom;
    final keyboardOpen = media.viewInsets.bottom > 0;
    final gutter = compact ? 14.0 : 16.0;
    final palette = context.palette;

    return PopScope(
      canPop: _tab == AppTab.home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _select(AppTab.home);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: palette.isDark
              ? Brightness.light
              : Brightness.dark,
          statusBarBrightness: palette.brightness,
          systemNavigationBarColor: palette.bg,
          systemNavigationBarIconBrightness: palette.isDark
              ? Brightness.light
              : Brightness.dark,
        ),
        child: Scaffold(
          backgroundColor: palette.bg,
          body: Stack(
            children: [
              const Positioned.fill(child: PageBackdrop()),
              RefreshIndicator(
                onRefresh: _refresh,
                color: palette.highlight,
                backgroundColor: palette.surface,
                edgeOffset: media.padding.top,
                child: CustomScrollView(
                  controller: _scroll,
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverToBoxAdapter(
                      child: _AppHeader(
                        tab: _tab,
                        compact: compact,
                        onOpenSettings: () => _select(AppTab.settings),
                      ),
                    ),
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        gutter,
                        8,
                        gutter,
                        124 + bottomInset,
                      ),
                      sliver: _TabEnter(
                        key: ValueKey(_tab),
                        sliver: switch (_tab) {
                          AppTab.home => HomeTab(
                            onOpenInsights: () => _select(AppTab.insights),
                            onOpenCards: () => _select(AppTab.accounts),
                          ),
                          AppTab.insights => const InsightsTab(),
                          AppTab.accounts => const CardsTab(),
                          AppTab.settings => const SettingsTab(),
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const StatusBarScrim(),
              // Hidden while typing, so it doesn't ride up on the keyboard.
              // The bar floats clear of the bottom edge (and the gesture
              // bar), over a fade so rows slide away under it.
              if (!keyboardOpen) ...[
                const BottomFade(),
                Positioned(
                  left: 14,
                  right: 14,
                  bottom: math.max(16, bottomInset + 8),
                  child: Dock(
                    tabs: [
                      for (final tab in AppTab.values)
                        (label: tab.label, icon: tab.icon),
                    ],
                    current: _tab.index,
                    onSelect: (i) => _select(AppTab.values[i]),
                    onAdd: _add,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The top of every main screen: the "eXsy" wordmark, and on Home the
/// tracking pill and the bell.
class _AppHeader extends ConsumerWidget {
  const _AppHeader({
    required this.tab,
    required this.compact,
    required this.onOpenSettings,
  });

  final AppTab tab;
  final bool compact;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tracking =
        ref.watch(captureAccessProvider.select((a) => a.sms)) != false;
    final unnamed = (ref.watch(spaceTransactionsProvider).value ?? const [])
        .where(needsMerchant)
        .length;
    final side = compact ? 16.0 : 18.0;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        side,
        MediaQuery.paddingOf(context).top + 12,
        side,
        20,
      ),
      child: SizedBox(
        height: 40,
        child: Row(
          children: [
            const ExsyWordmark(),
            const Spacer(),
            if (tab == AppTab.home) ...[
              StatusChip(
                label: tracking ? 'Tracking' : 'Tracker off',
                on: tracking,
                onTap: tracking ? null : onOpenSettings,
              ),
              const SizedBox(width: 8),
            ],
            const ThemeToggle(),
            if (tab == AppTab.home) ...[
              const SizedBox(width: 8),
              RoundIconButton(
                icon: Lucide.bell,
                label: 'Notifications',
                badge: unnamed > 0,
                onPressed: () => showToast(
                  context,
                  unnamed == 0
                      ? "You're all caught up"
                      : '$unnamed payment${unnamed == 1 ? ' needs' : 's need'} a name',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A page arriving: it fades in as it rises 10px, over 0.45 s - the
/// prototype's `viewIn`. Key it by the page so each switch replays it.
class _TabEnter extends StatefulWidget {
  const _TabEnter({super.key, required this.sliver});

  final Widget sliver;

  @override
  State<_TabEnter> createState() => _TabEnterState();
}

class _TabEnterState extends State<_TabEnter>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );
  late final Animation<double> _t = CurvedAnimation(
    parent: _c,
    curve: const Cubic(0.2, 0.8, 0.2, 1),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 1;
    } else if (!_c.isCompleted && !_c.isAnimating) {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _t,
      builder: (context, _) => SliverPadding(
        padding: EdgeInsets.only(top: 10 * (1 - _t.value)),
        sliver: SliverOpacity(
          opacity: _t.value.clamp(0.0, 1.0),
          sliver: PageFades(child: widget.sliver),
        ),
      ),
    );
  }
}
