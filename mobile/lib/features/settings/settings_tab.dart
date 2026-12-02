import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_version.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/exsy_palette.dart';
import '../../core/widgets/lucide_icon.dart';
import '../../core/widgets/mesh_card.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/parts.dart';
import '../../core/widgets/toast.dart';
import '../../data/app_providers.dart';
import '../../data/backup/backup_service.dart';
import '../../data/local/app_database.dart';
import '../auth/auth_controller.dart';
import '../backup/backup_lock_screen.dart';
import '../capture/capture_access.dart';
import '../home/home_cards.dart';
import '../shared/page_title.dart';
import '../spaces/spaces_screen.dart';
import '../statements/import_statement_screen.dart';
import 'sign_out_sheet.dart';

/// Settings: the Google account and its backup, what exsy is allowed to
/// catch, the user's data, the look, and signing out.
class SettingsTab extends ConsumerStatefulWidget {
  const SettingsTab({super.key});

  @override
  ConsumerState<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends ConsumerState<SettingsTab> {
  Future<void> _backUp() async {
    final backup = ref.read(backupServiceProvider);
    bool ok;
    try {
      ok = backup.status.needsAccess
          ? await backup.reconnect()
          : await backup.backUpNow();
    } catch (_) {
      if (!mounted) return;
      showToast(context, "Google couldn't open its permission window - try again");
      return;
    }
    if (!mounted) return;
    showToast(
      context,
      ok
          ? 'Backed up to your Google Drive'
          : (backup.status.problem ?? "Couldn't back up"),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final access = ref.watch(captureAccessProvider);
    final capture = ref.read(captureAccessProvider.notifier);
    final email = ref.watch(authControllerProvider).email ?? '';
    final name = ref.watch(accountNameProvider).value;
    final backup =
        ref.watch(backupStatusProvider).value ?? const BackupStatus();
    final lock = ref.watch(backupLockProvider).value;
    final spaces = ref.watch(spacesProvider).value ?? const <Space>[];
    final accounts =
        ref.watch(bankAccountsProvider).value ?? const <BankAccount>[];
    final mode = ref.watch(themeModeProvider).value ?? ThemeMode.light;
    final tracked = [
      for (final a in accounts)
        if (a.spaceId != null) a,
    ];

    Widget group(String title, List<Widget> rows) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHead(title: title),
        GlanceCard(
          radius: 28,
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final (i, r) in rows.indexed) ...[
                if (i > 0) Divider(height: 1, thickness: 1, color: p.line),
                r,
              ],
            ],
          ),
        ),
      ],
    );

    return SliverToBoxAdapter(
      child: Reveal.fadeUp(
        duration: const Duration(milliseconds: 500),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PageTitle('Settings'),
            _ProfileCard(
              name: name,
              email: email,
              backupText: backup.busy
                  ? 'Backing up…'
                  : (backup.lastBackupAt == null
                        ? 'Not backed up yet'
                        : backupDetail(backup, DateTime.now())),
              busy: backup.busy,
              onBackUp: backup.busy ? null : _backUp,
            ),
            group('Catching payments', [
              _SwitchRow(
                icon: Lucide.messageSquare,
                title: 'Bank SMS capture',
                detail: 'Reads debit and credit messages from your banks',
                on: access.sms ?? false,
                onTap: access.sms == true
                    ? () =>
                          showToast(context, 'Turn it off in Android settings')
                    : capture.enableSms,
              ),
              _SwitchRow(
                icon: Lucide.bell,
                title: 'UPI app notifications',
                detail: 'Catches money you receive in GPay, PhonePe, Paytm',
                on: access.notifications ?? false,
                onTap: capture.openNotificationSettings,
              ),
              _SwitchRow(
                icon: Lucide.zap,
                title: 'Run in background',
                detail: 'Keeps catching payments with the screen off',
                on: access.background ?? false,
                onTap: access.background == true
                    ? () => showToast(
                        context,
                        'exsy keeps catching payments with the screen off',
                      )
                    : capture.allowBackground,
              ),
              _SwitchRow(
                icon: Lucide.arrowUpRight,
                title: 'GPay payment reader',
                detail:
                    'Reads GPay\'s "Paid to" screen when a payment completes',
                on: access.screenReader ?? false,
                onTap: capture.openScreenReaderSettings,
              ),
            ]),
            group('Your data', [
              _NavRow(
                icon: Lucide.layers,
                title: 'Spaces & accounts',
                detail:
                    '${spaces.map((s) => s.name).join(', ')}'
                    '${tracked.isEmpty ? '' : ' · ${tracked.map((a) => '${a.bank} ••${a.digits}').join(', ')}'}',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const SpacesScreen()),
                ),
              ),
              _NavRow(
                icon: Lucide.fileUp,
                title: 'Import a statement',
                detail: 'Fill gaps from your monthly bank statement',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const ImportStatementScreen(),
                  ),
                ),
              ),
              _NavRow(
                icon: Lucide.cloudUpload,
                title: 'Backup lock',
                detail: lock == BackupLockMode.exsy
                    ? "exsy's lock - even Google can't read it; your spare code opens it on a new phone"
                    : "Google's lock - kept like your other Drive files, nothing to remember",
                trailing: lock == BackupLockMode.exsy
                    ? "exsy's lock"
                    : "Google's lock",
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const BackupLockScreen(),
                  ),
                ),
              ),
            ]),
            group('Appearance', [
              _ThemeRow(
                mode: mode,
                onChanged: (m) => ref
                    .read(databaseProvider)
                    .setSetting('theme_choice', m.name),
              ),
            ]),
            const SizedBox(height: 14),
            _SignOutRow(onTap: () => showSignOutSheet(context)),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 18, 4, 0),
              child: Text(
                'exsy $exsyVersion · your payments never leave your phone and your own Drive',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppText.sans,
                  fontSize: 11.5,
                  height: 1.5,
                  color: p.muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.name,
    required this.email,
    required this.backupText,
    required this.busy,
    required this.onBackUp,
  });

  final String? name;
  final String email;
  final String backupText;
  final bool busy;
  final VoidCallback? onBackUp;

  static String masked(String email) {
    final at = email.indexOf('@');
    if (at < 2) return email;
    return '${email[0]}•••••${email.substring(at)}';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final colors = p.meshes.leaf;
    final first = firstName(name) ?? (email.isEmpty ? 'e' : email[0]);
    return MeshCard(
      colors: colors,
      radius: 30,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  first[0].toUpperCase(),
                  style: const TextStyle(
                    fontFamily: AppText.display,
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                    color: ExsyPalette.ink,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      first.length > 1 ? first : 'Your account',
                      style: const TextStyle(
                        fontFamily: AppText.display,
                        fontSize: 19,
                        fontWeight: FontWeight.w600,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${masked(email)} · Google',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppText.sans,
                        fontSize: 12,
                        color: Color(0xCCFFFFFF),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: const Color(0x2EFFFFFF),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: const Color(0x47FFFFFF)),
                ),
                child: const Text(
                  exsyVersion,
                  style: TextStyle(
                    fontFamily: AppText.sans,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          FrostedPanel(
            padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Last backup',
                        style: TextStyle(
                          fontFamily: AppText.sans,
                          fontSize: 11,
                          color: Color(0xBFFFFFFF),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        backupText,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: AppText.display,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          height: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                PillButton(
                  label: busy ? 'Backing up' : 'Back up',
                  icon: Lucide.cloudUpload,
                  onPressed: onBackUp,
                  height: 40,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RowIcon extends StatelessWidget {
  const _RowIcon(this.icon);

  final Lucide icon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: const Alignment(-0.6, -1),
          end: const Alignment(0.6, 1),
          colors: [
            const Color(0x57C9DB5A),
            p.isDark ? const Color(0x0F3B901A) : const Color(0x143B901A),
          ],
        ),
      ),
      child: Center(child: LucideIcon(icon, size: 18, color: p.highlight)),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.icon,
    required this.title,
    required this.detail,
    required this.on,
    required this.onTap,
  });

  final Lucide icon;
  final String title;
  final String detail;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            _RowIcon(icon),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontFamily: AppText.sans,
                      fontSize: 15,
                      height: 1.2,
                      fontWeight: FontWeight.w600,
                      color: on ? p.text : p.muted,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    detail,
                    style: TextStyle(
                      fontFamily: AppText.sans,
                      fontSize: 12.5,
                      height: 1.35,
                      color: p.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            IgnorePointer(
              child: ExsySwitch(value: on, onChanged: (_) {}, label: title),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavRow extends StatelessWidget {
  const _NavRow({
    required this.icon,
    required this.title,
    required this.detail,
    required this.onTap,
    this.trailing,
  });

  final Lucide icon;
  final String title;
  final String detail;
  final String? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            _RowIcon(icon),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontFamily: AppText.sans,
                      fontSize: 15,
                      height: 1.2,
                      fontWeight: FontWeight.w600,
                      color: p.text,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    detail,
                    style: TextStyle(
                      fontFamily: AppText.sans,
                      fontSize: 12.5,
                      height: 1.35,
                      color: p.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (trailing != null) ...[
              Text(
                trailing!,
                style: TextStyle(
                  fontFamily: AppText.sans,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: p.highlight,
                ),
              ),
              const SizedBox(width: 4),
            ],
            LucideIcon(Lucide.chevronRight, size: 17, color: p.muted),
          ],
        ),
      ),
    );
  }
}

class _ThemeRow extends StatelessWidget {
  const _ThemeRow({required this.mode, required this.onChanged});

  final ThemeMode mode;
  final ValueChanged<ThemeMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          _RowIcon(p.isDark ? Lucide.moon : Lucide.sun),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Theme',
                  style: TextStyle(
                    fontFamily: AppText.sans,
                    fontSize: 15,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                    color: p.text,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  mode == ThemeMode.system
                      ? 'Follows your phone'
                      : 'Same as the button up top',
                  style: TextStyle(
                    fontFamily: AppText.sans,
                    fontSize: 12.5,
                    color: p.muted,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: p.surface2,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (m, label) in const [
                  (ThemeMode.system, 'Auto'),
                  (ThemeMode.dark, 'Dark'),
                  (ThemeMode.light, 'Light'),
                ])
                  GestureDetector(
                    onTap: () => onChanged(m),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      height: 28,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: m == mode
                            ? p.pillBg
                            : p.pillBg.withValues(alpha: 0),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        label,
                        style: TextStyle(
                          fontFamily: AppText.sans,
                          fontSize: 12,
                          height: 1,
                          fontWeight: FontWeight.w600,
                          color: m == mode ? p.pillFg : p.muted,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SignOutRow extends StatelessWidget {
  const _SignOutRow({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 50,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: p.line2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            LucideIcon(Lucide.logOut, size: 17, color: p.quiet),
            const SizedBox(width: 8),
            Text(
              'Sign out',
              style: TextStyle(
                fontFamily: AppText.sans,
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: p.quiet,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Backed up 2 min ago · 38 KB", or why it isn't.
String backupDetail(BackupStatus status, DateTime now) {
  final problem = status.problem;
  if (problem != null) return problem;
  final at = status.lastBackupAt;
  if (at == null) return 'Not backed up yet';
  final size = status.sizeBytes;
  final kb = size == null
      ? ''
      : ' · ${(size / 1024).toStringAsFixed(size < 10240 ? 1 : 0)} KB';
  return '${backupAge(at, now)}$kb';
}

/// "just now", "4 min ago", "3 h ago", "on 28 Oct".
String backupAge(DateTime at, DateTime now) {
  final gap = now.difference(at);
  if (gap.inMinutes < 1) return 'just now';
  if (gap.inMinutes < 60) return '${gap.inMinutes} min ago';
  if (gap.inHours < 24) return '${gap.inHours} h ago';
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return 'on ${at.day} ${months[at.month - 1]}';
}
