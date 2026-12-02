import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/headings.dart';
import '../../core/widgets/lucide_icon.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/sheet.dart';
import '../../core/widgets/status_bar_scrim.dart';
import '../../core/widgets/toast.dart';
import '../../data/app_providers.dart';
import '../../data/backup/backup_lock.dart';
import '../../data/backup/backup_service.dart';
import '../../data/backup/key_safe.dart';
import 'lock_choice.dart';

/// Settings → Backup lock: which lock is on, the spare code (after the
/// phone's own fingerprint or PIN), a new code, and switching locks.
class BackupLockScreen extends ConsumerStatefulWidget {
  const BackupLockScreen({super.key});

  @override
  ConsumerState<BackupLockScreen> createState() => _BackupLockScreenState();
}

class _BackupLockScreenState extends ConsumerState<BackupLockScreen> {
  StoredKey? _revealed;
  bool _busy = false;

  /// Whether the phone still keeps a spare code - switching back to exsy's
  /// lock can then keep it.
  late final Future<bool> _hasSavedCode = ref
      .read(backupServiceProvider)
      .spareCode()
      .then((c) => c != null);

  Future<void> _useExsyLockAgain() async {
    setState(() => _busy = true);
    final ok = await ref.read(backupServiceProvider).useExsyLockAgain();
    if (!mounted) return;
    setState(() => _busy = false);
    showToast(
      context,
      ok
          ? "exsy's own lock is back on - same spare code"
          : 'Make a new spare code to turn it on',
    );
  }

  /// Asks for the phone's fingerprint or PIN, then shows the code. A phone
  /// with no screen lock shows it straight away - anyone holding it could
  /// open exsy anyway.
  Future<void> _showCode() async {
    setState(() => _busy = true);
    try {
      var allowed = false;
      try {
        allowed = await LocalAuthentication().authenticate(
          localizedReason: 'Unlock to see your exsy spare code',
          persistAcrossBackgrounding: true,
        );
      } on LocalAuthException catch (e) {
        allowed = e.code == LocalAuthExceptionCode.noCredentialsSet;
      }
      if (!allowed) return;
      final code = await ref.read(backupServiceProvider).spareCode();
      if (!mounted) return;
      if (code == null) {
        showToast(context, "This phone doesn't have the code - make a new one");
      } else {
        setState(() => _revealed = code);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _useGoogleLock() async {
    final confirmed = await showExsySheet<bool>(
      context,
      builder: (context) => SheetScaffold(
        eyebrow: "GOOGLE'S LOCK",
        title: "Switch to Google's lock?",
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              "Your next backup is kept like your other Drive files - Google could read it. This phone keeps exsy's "
              'key, so switching back later keeps the same spare code.',
              style: TextStyle(
                color: AppColors.quiet,
                fontSize: 13,
                height: 1.6,
              ),
            ),
            const SizedBox(height: 22),
            PrimaryButton(
              label: "Use Google's lock",
              onPressed: () => Navigator.of(context).pop(true),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _busy = true;
      _revealed = null;
    });
    final ok = await ref.read(backupServiceProvider).useGoogleLock();
    if (!mounted) return;
    setState(() => _busy = false);
    showToast(
      context,
      ok
          ? "Backed up with Google's lock"
          : "Switched - it'll back up when it can",
    );
  }

  void _open(Widget screen) {
    setState(() => _revealed = null);
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final lock = ref.watch(backupLockProvider).value;
    final exsy = lock == BackupLockMode.exsy;
    final revealed = _revealed;

    return Scaffold(
      body: Stack(
        children: [
          CustomScrollView(
            slivers: [
              SliverSafeArea(
                bottom: false,
                sliver: SliverPadding(
                  padding: const EdgeInsets.fromLTRB(22, 16, 22, 0),
                  sliver: SliverToBoxAdapter(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: SquareIconButton(
                        icon: Lucide.arrowLeft,
                        label: 'Back',
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  25,
                  28,
                  25,
                  32 + MediaQuery.paddingOf(context).bottom,
                ),
                sliver: SliverToBoxAdapter(
                  child: Reveal.fadeUp(
                    duration: const Duration(milliseconds: 350),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        PageIntro(
                          eyebrow: 'YOUR BACKUP',
                          lead: exsy ? "exsy's own" : "Google's",
                          accent: 'lock.',
                        ),
                        Text(
                          exsy
                              ? "Even Google can't read your backup. This phone keeps the key; your spare code opens "
                                    "it on a new phone that wasn't restored from your Google backup."
                              : 'Your backup is kept like your other Drive files - Google keeps it safe, and could '
                                    'read it. Any phone you sign in on gets it back, with nothing to remember.',
                          style: TextStyle(
                            color: AppColors.quiet,
                            fontSize: 13,
                            height: 1.6,
                          ),
                        ),
                        const SizedBox(height: 26),
                        if (exsy) ...[
                          if (revealed != null)
                            _CodeCard(code: revealed)
                          else
                            PrimaryButton(
                              label: 'Show spare code',
                              loading: _busy,
                              onPressed: _showCode,
                            ),
                          const SizedBox(height: 12),
                          CompactButton(
                            label: 'MAKE A NEW CODE',
                            filled: false,
                            onPressed: () => _open(
                              const LockChoiceScreen(newCodeOnly: true),
                            ),
                          ),
                          const SizedBox(height: 8),
                          CompactButton(
                            label: "SWITCH TO GOOGLE'S LOCK",
                            filled: false,
                            onPressed: _busy ? () {} : _useGoogleLock,
                          ),
                        ] else
                          FutureBuilder<bool>(
                            future: _hasSavedCode,
                            builder: (context, saved) => saved.data == true
                                ? Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      PrimaryButton(
                                        label: "Back to exsy's lock, same code",
                                        loading: _busy,
                                        onPressed: _useExsyLockAgain,
                                      ),
                                      const SizedBox(height: 12),
                                      CompactButton(
                                        label: 'USE A NEW CODE INSTEAD',
                                        filled: false,
                                        onPressed: () => _open(
                                          const LockChoiceScreen(
                                            newCodeOnly: true,
                                          ),
                                        ),
                                      ),
                                    ],
                                  )
                                : PrimaryButton(
                                    label: "Switch to exsy's own lock",
                                    onPressed: () => _open(
                                      const LockChoiceScreen(
                                        initial: BackupLockMode.exsy,
                                      ),
                                    ),
                                  ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const StatusBarScrim(),
        ],
      ),
    );
  }
}

class _CodeCard extends StatelessWidget {
  const _CodeCard({required this.code});

  final StoredKey code;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.limeDim),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            code.kind == CodeKind.exsy
                ? 'SPARE CODE · MADE BY EXSY'
                : 'SPARE CODE · YOUR OWN',
            style: AppText.label,
          ),
          const SizedBox(height: 12),
          SelectableText(
            code.code,
            style: code.kind == CodeKind.exsy
                ? AppText.monoBold(15, color: AppColors.primary)
                : TextStyle(
                    color: AppColors.primary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
          ),
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: CompactButton(
              label: 'COPY CODE',
              icon: Lucide.notepadText,
              filled: false,
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: code.code));
                if (context.mounted) showToast(context, 'Spare code copied');
              },
            ),
          ),
        ],
      ),
    );
  }
}
