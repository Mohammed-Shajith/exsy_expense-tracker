import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/widgets/brand.dart';
import '../../core/theme/exsy_palette.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/fox.dart';
import '../../core/widgets/parts.dart';
import '../../core/widgets/headings.dart';
import '../../core/widgets/lucide_icon.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/tile.dart';
import '../../data/accounts/account_matching.dart';
import '../../data/app_providers.dart';
import '../../data/sms/sms_capture.dart';
import '../capture/capture_access.dart';
import '../spaces/account_display.dart';
import '../spaces/space_sheets.dart';

TextStyle get _note =>
    TextStyle(color: AppColors.quiet, fontSize: 12, height: 1.6);

/// First run, before anything is captured: finds the bank accounts named in
/// the user's SMS alerts, lets them tick the ones exsy should track, and
/// asks whether to keep those together in one space or split them across a
/// few.
class SetupScreen extends ConsumerStatefulWidget {
  const SetupScreen({super.key});

  @override
  ConsumerState<SetupScreen> createState() => _SetupScreenState();
}

enum _Step { access, accounts, spaces, finishing }

/// An account on the setup list, and what the user chose for it.
class _Pick {
  _Pick(this.account, {this.alerts = 0, this.latest});

  final AccountRef account;
  final int alerts;
  final DateTime? latest;
  bool track = true;

  /// Which of the space names it goes into.
  int space = 0;
}

class _SetupScreenState extends ConsumerState<SetupScreen> {
  /// Null while checking whether SMS access is already granted.
  _Step? _step;

  /// Null while the SMS are being read.
  List<_Pick>? _picks;

  /// Whether [_picks] came from reading the SMS, rather than being typed in.
  bool _searched = false;
  final _spaceNames = [TextEditingController(text: 'Personal')];

  /// The space field just added, which takes the keyboard.
  TextEditingController? _newSpace;
  String? _error;

  final _since = SmsCapture.backfillStart(DateTime.now());

  String get _sinceText =>
      DateFormat('d MMMM').format(_since).replaceAll(' ', '\u00A0');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _begin());
  }

  @override
  void dispose() {
    for (final controller in _spaceNames) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _begin() async {
    final sms = ref.read(smsBridgeProvider);
    final granted = sms.isSupported && await sms.hasPermission();
    if (!mounted) return;
    if (granted) {
      await _discover();
    } else if (!sms.isSupported) {
      _skipSms();
    } else {
      setState(() => _step = _Step.access);
    }
  }

  Future<void> _allowSms() async {
    await ref.read(captureAccessProvider.notifier).enableSms();
    if (mounted && ref.read(captureAccessProvider).sms == true)
      await _discover();
  }

  void _skipSms() {
    setState(() {
      _picks = [];
      _searched = false;
      _step = _Step.accounts;
    });
  }

  Future<void> _discover() async {
    setState(() {
      _step = _Step.accounts;
      _picks = null;
      _searched = true;
      _error = null;
    });
    var picks = <_Pick>[];
    String? error;
    try {
      final found = await ref.read(accountsServiceProvider).discover();
      picks = [
        for (final d in found) _Pick(d.ref, alerts: d.alerts, latest: d.latest),
      ];
    } on PlatformException catch (e) {
      error =
          "Couldn't read your SMS (${e.message ?? e.code}). Add your accounts by hand instead.";
    }
    if (!mounted) return;
    setState(() {
      _picks = picks;
      _error = error;
    });
  }

  Future<void> _addByHand() async {
    final account = await showAddAccountSheet(context);
    if (account == null || !mounted) return;
    final picks = _picks ?? <_Pick>[];
    final known = picks
        .where(
          (p) =>
              p.account.bank == account.bank &&
              digitsMatch(p.account.digits, account.digits),
        )
        .firstOrNull;
    setState(() {
      if (known != null) {
        known.track = true;
      } else {
        _picks = [...picks, _Pick(account)];
      }
    });
  }

  void _addSpace() =>
      setState(() => _spaceNames.add(_newSpace = TextEditingController()));

  void _removeSpace(int index) {
    final removed = _spaceNames[index];
    setState(() {
      _spaceNames.removeAt(index);
      for (final pick in _picks ?? const <_Pick>[]) {
        if (pick.space == index) {
          pick.space = 0;
        } else if (pick.space > index) {
          pick.space--;
        }
      }
    });
    // Its field is still on screen until the next frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Future<void> _finish() async {
    final names = [for (final c in _spaceNames) c.text.trim()];
    final problem = names.any((n) => n.isEmpty)
        ? 'Give every space a name.'
        : names.map((n) => n.toLowerCase()).toSet().length < names.length
        ? 'Two spaces have the same name.'
        : null;
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _error = null;
      _step = _Step.finishing;
    });
    try {
      // Once this is done, Home takes over from this screen.
      await ref
          .read(accountsServiceProvider)
          .completeSetup(
            spaceNames: names,
            accounts: [
              for (final pick in _picks ?? const <_Pick>[])
                (
                  ref: pick.account,
                  spaceIndex: pick.track
                      ? math.min(pick.space, names.length - 1)
                      : null,
                ),
            ],
          );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _step = _Step.spaces;
        _error = "Couldn't finish setting up: $e";
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Back from the system settings with SMS access allowed.
    ref.listen(captureAccessProvider.select((a) => a.sms), (_, granted) {
      if (granted == true && _step == _Step.access) _discover();
    });

    final media = MediaQuery.of(context);
    final gutter = media.size.width <= 360 ? 19.0 : 25.0;
    final stepNumber = switch (_step) {
      _Step.access => 1,
      _Step.accounts => 2,
      _Step.spaces => 3,
      _ => null,
    };

    return PopScope(
      canPop: _step != _Step.spaces,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _step == _Step.spaces)
          setState(() => _step = _Step.accounts);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: context.palette.isDark
              ? Brightness.light
              : Brightness.dark,
          statusBarBrightness: context.palette.brightness,
          systemNavigationBarColor: AppColors.background,
          systemNavigationBarIconBrightness: context.palette.isDark
              ? Brightness.light
              : Brightness.dark,
        ),
        child: Scaffold(
          backgroundColor: context.palette.bg,
          body: Stack(
            children: [
              const Positioned.fill(child: PageBackdrop()),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  gutter,
                  media.padding.top + 16,
                  gutter,
                  0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const ExsyWordmark(),
                        const Spacer(),
                        if (stepNumber != null) ...[
                          Text(
                            'Step $stepNumber of 3',
                            style: TextStyle(
                              fontFamily: AppText.sans,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: context.palette.muted,
                            ),
                          ),
                          const SizedBox(width: 10),
                          for (var i = 1; i <= 3; i++)
                            Container(
                              margin: const EdgeInsets.only(left: 4),
                              width: i == stepNumber ? 14 : 6,
                              height: 6,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                gradient: i <= stepNumber
                                    ? const LinearGradient(
                                        colors: [
                                          ExsyPalette.leafDeep,
                                          ExsyPalette.leafLight,
                                        ],
                                      )
                                    : null,
                                color: i <= stepNumber
                                    ? null
                                    : context.palette.track,
                              ),
                            ),
                        ],
                      ],
                    ),
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),
                        child: KeyedSubtree(
                          key: ValueKey(_step),
                          child: switch (_step) {
                            null => const SizedBox.shrink(),
                            _Step.access => _accessStep(),
                            _Step.accounts => _accountsStep(),
                            _Step.spaces => _spacesStep(),
                            _Step.finishing => _finishingStep(),
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _accessStep() {
    final asked = ref.watch(captureAccessProvider.select((a) => a.askedForSms));
    return _StepLayout(
      pose: FoxPose.phone,
      lead: "Let's find",
      accent: 'your accounts.',
      intro:
          "exsy records your payments from your bank's SMS alerts. First it reads them back to $_sinceText "
          'to see which bank accounts you have - then you pick the ones to track.',
      actions: [
        PrimaryButton(
          label: asked ? 'Open settings to allow SMS' : 'Allow SMS access',
          onPressed: _allowSms,
        ),
        _TextAction('SKIP - ADD ACCOUNTS BY HAND', _skipSms),
      ],
      children: const [
        _Point(
          Lucide.messageSquare,
          'Only messages from banks and other businesses are read - never personal chats.',
        ),
        _Point(
          Lucide.landmark,
          'An alert counts only when it comes from your bank and names one of your accounts.',
        ),
        _Point(
          Lucide.layers,
          'Keep your accounts together, or split them into spaces - say, Personal and Shop.',
        ),
      ],
    );
  }

  Widget _accountsStep() {
    final picks = _picks;
    final tracked = picks?.where((p) => p.track).length ?? 0;
    return _StepLayout(
      pose: FoxPose.check,
      lead: 'Which ones',
      accent: 'are yours?',
      intro: _searched
          ? "These accounts appear in your bank's SMS since $_sinceText. Tick the ones exsy should record - "
                'alerts from the rest are ignored.'
          : 'Add the bank accounts exsy should record. It matches their SMS alerts by the last digits of the '
                'account number.',
      actions: [
        PrimaryButton(
          label: tracked == 0
              ? 'Continue without accounts'
              : 'Continue with $tracked account${tracked == 1 ? '' : 's'}',
          onPressed: picks == null
              ? null
              : () => setState(() => _step = _Step.spaces),
        ),
      ],
      children: [
        if (picks == null)
          const _Loading('Reading your bank SMS…')
        else ...[
          if (picks.isEmpty && _searched && _error == null)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(
                'No bank alerts since $_sinceText. Add your account by hand, or carry on - exsy asks about '
                'each new account when its first alert arrives.',
                style: _note,
              ),
            ),
          for (final (i, pick) in picks.indexed)
            Reveal.fadeUp(
              delay: Duration(milliseconds: 50 * math.min(i, 6)),
              child: _AccountTile(
                pick: pick,
                onTap: () => setState(() => pick.track = !pick.track),
              ),
            ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: CompactButton(
              label: 'ADD AN ACCOUNT BY HAND',
              filled: false,
              onPressed: _addByHand,
            ),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 14),
          Text(
            _error!,
            style: const TextStyle(
              color: AppColors.alert,
              fontSize: 11,
              height: 1.5,
            ),
          ),
        ],
      ],
    );
  }

  Widget _spacesStep() {
    final tracked = [
      for (final p in _picks ?? const <_Pick>[])
        if (p.track) p,
    ];
    final names = [
      for (final (i, c) in _spaceNames.indexed)
        c.text.trim().isEmpty ? 'Space ${i + 1}' : c.text.trim(),
    ];
    return _StepLayout(
      pose: FoxPose.boxes,
      lead: 'One space,',
      accent: 'or a few?',
      intro:
          "A space is a separate set of records - Personal, Shop, Family. Each bank account's money goes "
          'into one space, and Home shows one space at a time. One is plenty for most people; you can add more '
          'later.',
      actions: [
        PrimaryButton(label: 'Start tracking', onPressed: _finish),
        _TextAction('BACK', () => setState(() => _step = _Step.accounts)),
      ],
      children: [
        FieldLabel(
          label: _spaceNames.length == 1 ? 'Your space' : 'Your spaces',
          child: Column(
            children: [
              for (final (i, controller) in _spaceNames.indexed)
                Padding(
                  key: ObjectKey(controller),
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: controller,
                          autofocus: controller == _newSpace,
                          maxLength: 24,
                          textCapitalization: TextCapitalization.words,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                          decoration: const InputDecoration(
                            hintText: 'Name',
                            counterText: '',
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      if (_spaceNames.length > 1) ...[
                        const SizedBox(width: 10),
                        SquareIconButton(
                          icon: Lucide.x,
                          label: 'Remove ${names[i]}',
                          onPressed: () => _removeSpace(i),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: CompactButton(
            label: 'ADD A SPACE',
            filled: false,
            onPressed: _addSpace,
          ),
        ),
        if (_spaceNames.length > 1 && tracked.isNotEmpty) ...[
          const SizedBox(height: 30),
          Text(
            'Which space does each account go into?',
            style: TextStyle(
              color: AppColors.quiet,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 14),
          for (final pick in tracked) ...[
            Text(
              accountLabel(pick.account.bank, pick.account.digits),
              style: AppText.monoBold(12, color: AppColors.foreground),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (i, name) in names.indexed)
                  OptionChip(
                    label: name,
                    selected: pick.space == i,
                    onTap: () => setState(() => pick.space = i),
                  ),
              ],
            ),
            const SizedBox(height: 18),
          ],
        ],
        if (_error != null) ...[
          const SizedBox(height: 14),
          Text(
            _error!,
            style: const TextStyle(
              color: AppColors.alert,
              fontSize: 11,
              height: 1.5,
            ),
          ),
        ],
      ],
    );
  }

  Widget _finishingStep() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: 28,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Setting up your spaces',
            style: AppText.h2.copyWith(fontSize: 19),
          ),
          const SizedBox(height: 8),
          Text(
            'Reading your bank SMS since $_sinceText…',
            style: _note,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// A setup step: headline and intro over [children], with [actions]
/// pinned to the bottom.
class _StepLayout extends StatelessWidget {
  const _StepLayout({
    required this.pose,
    required this.lead,
    required this.accent,
    required this.intro,
    required this.children,
    required this.actions,
  });

  final FoxPose pose;
  final String lead;
  final String accent;
  final String intro;
  final List<Widget> children;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(top: 12, bottom: 24),
            children: [
              Center(child: ExsyFox(pose: pose, height: 118)),
              const SizedBox(height: 14),
              Reveal.fadeUp(
                child: AccentHeadline(lead: lead, accent: accent),
              ),
              const SizedBox(height: 16),
              Text(intro, style: _note),
              const SizedBox(height: 26),
              ...children,
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.only(
            top: 8,
            bottom: math.max(16, MediaQuery.paddingOf(context).bottom + 8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: actions,
          ),
        ),
      ],
    );
  }
}

class _Point extends StatelessWidget {
  const _Point(this.icon, this.text);

  final Lucide icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBadge(icon: icon, iconSize: 16),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(
                text,
                style: const TextStyle(fontSize: 12, height: 1.5),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A ticked or unticked account: bank and digits, and how often its alerts
/// turned up.
class _AccountTile extends StatelessWidget {
  const _AccountTile({required this.pick, required this.onTap});

  final _Pick pick;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final latest = pick.latest;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        checked: pick.track,
        label: accountLabel(pick.account.bank, pick.account.digits),
        child: Tile(
          onTap: onTap,
          borderColor: pick.track ? AppColors.limeDim : null,
          padding: const EdgeInsets.all(15),
          child: Row(
            children: [
              Tickbox(checked: pick.track),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pick.account.bank,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '•••• ${pick.account.digits}',
                      style: AppText.monoBold(12, color: AppColors.foreground),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    pick.alerts == 0
                        ? 'ADDED BY HAND'
                        : '${pick.alerts} ALERT${pick.alerts == 1 ? '' : 'S'}',
                    style: AppText.label,
                  ),
                  if (latest != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      'LAST ${DateFormat('d MMM').format(latest).toUpperCase()}',
                      style: AppText.label,
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Row(
        children: [
          const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 12),
          Text(text, style: TextStyle(color: AppColors.quiet, fontSize: 12)),
        ],
      ),
    );
  }
}

class _TextAction extends StatelessWidget {
  const _TextAction(this.label, this.onPressed);

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: TextButton(
        onPressed: onPressed,
        child: Text(label, style: AppText.monoBold(10)),
      ),
    );
  }
}
