import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/headings.dart';
import '../../core/widgets/lucide_icon.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/toast.dart';
import '../../data/app_providers.dart';
import '../../data/backup/backup_lock.dart';
import '../../data/backup/backup_service.dart';

/// "How should exsy lock your backup?" - shown once to a new user after
/// signing in (before setup), and from Settings to switch, or to make a new
/// spare code ([newCodeOnly]).
class LockChoiceScreen extends ConsumerWidget {
  const LockChoiceScreen({
    super.key,
    this.initial = BackupLockMode.google,
    this.newCodeOnly = false,
  });

  final BackupLockMode initial;

  /// Only a new spare code for exsy's lock - no choice of lock.
  final bool newCodeOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final media = MediaQuery.of(context);
    final gutter = media.size.width <= 360 ? 19.0 : 25.0;
    final pushed = Navigator.of(context).canPop();
    return Scaffold(
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          gutter,
          media.padding.top + 16,
          gutter,
          media.padding.bottom + 32,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (pushed) ...[
                  SquareIconButton(
                    icon: Lucide.arrowLeft,
                    label: 'Back',
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 14),
                ],
                const ExsyWordmark(),
              ],
            ),
            const SizedBox(height: 36),
            Reveal.fadeUp(
              child: newCodeOnly
                  ? const PageIntro(
                      eyebrow: "EXSY'S OWN LOCK",
                      lead: 'A new',
                      accent: 'spare code.',
                    )
                  : const PageIntro(
                      eyebrow: 'YOUR BACKUP',
                      lead: 'Lock it',
                      accent: 'your way.',
                    ),
            ),
            LockChooser(
              initial: newCodeOnly ? BackupLockMode.exsy : initial,
              newCodeOnly: newCodeOnly,
              onDone: () {
                if (pushed) Navigator.of(context).pop();
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// The choice itself: Google's lock or exsy's, and for exsy's, who makes
/// the spare code. Applies it, shows the code with the note to save it,
/// then calls [onDone].
class LockChooser extends ConsumerStatefulWidget {
  const LockChooser({
    super.key,
    required this.initial,
    required this.onDone,
    this.newCodeOnly = false,
  });

  final BackupLockMode initial;
  final VoidCallback onDone;
  final bool newCodeOnly;

  @override
  ConsumerState<LockChooser> createState() => _LockChooserState();
}

class _LockChooserState extends ConsumerState<LockChooser> {
  late BackupLockMode _mode = widget.initial;
  CodeKind _kind = CodeKind.exsy;
  final _own = TextEditingController();
  final _again = TextEditingController();

  /// Shown as it's typed - it's about to be saved and copied anyway, and a
  /// hidden code hides its typos.
  bool _show = true;
  bool _working = false;
  String? _error;

  @override
  void dispose() {
    _own.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    final backup = ref.read(backupServiceProvider);
    if (_mode == BackupLockMode.exsy && _kind == CodeKind.own) {
      if (!SpareCode.isStrongEnough(_own.text)) {
        setState(
          () => _error = 'Make it stronger: at least 12 characters with letters and numbers, or four words.',
        );
        return;
      }
      if (_own.text.trim() != _again.text.trim()) {
        setState(() => _error = "The two don't match.");
        return;
      }
    }
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      if (_mode == BackupLockMode.google) {
        await backup.useGoogleLock();
      } else {
        final code = _kind == CodeKind.exsy
            ? SpareCode.generate()
            : _own.text.trim();
        await backup.useExsyLock(code, _kind);
        final travels = await backup.keyTravels();
        if (!mounted) return;
        await showSpareCodeNote(
          context,
          code: code,
          kind: _kind,
          keyTravels: travels,
        );
      }
      if (mounted) widget.onDone();
    } catch (e) {
      if (mounted) setState(() => _error = "Couldn't set the lock: $e");
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final exsy = _mode == BackupLockMode.exsy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.newCodeOnly) ...[
          Text(
            'exsy backs up your payments to your own Google Drive. Choose how that backup is locked - '
            'you can change this later in Settings.',
            style: TextStyle(color: AppColors.quiet, fontSize: 13, height: 1.6),
          ),
          const SizedBox(height: 22),
          _Option(
            title: "Google's lock",
            tag: 'DEFAULT',
            body:
                'Nothing to remember. Your backup is kept like your other Drive files - Google keeps it safe, '
                'and could read it. Any phone you sign in on gets it back.',
            selected: !exsy,
            onTap: () => setState(() => _mode = BackupLockMode.google),
          ),
          const SizedBox(height: 10),
          _Option(
            title: "exsy's own lock",
            tag: 'PRIVATE',
            body:
                "Even Google can't read it. Your phone keeps the key - a reinstall, or a new phone restored "
                "from your Google backup, needs nothing. A spare code opens it on a new phone that wasn't.",
            selected: exsy,
            onTap: () => setState(() => _mode = BackupLockMode.exsy),
          ),
        ],
        AnimatedSize(
          duration: const Duration(milliseconds: 280),
          curve: Motion.easeOutQuint,
          alignment: Alignment.topCenter,
          child: !exsy
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: EdgeInsets.only(top: widget.newCodeOnly ? 0 : 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('YOUR SPARE CODE', style: AppText.label),
                      const SizedBox(height: 12),
                      _Option(
                        title: 'exsy makes it for me',
                        tag: 'STRONGEST',
                        body: "25 random letters and numbers. You just save it - nothing to invent.",
                        selected: _kind == CodeKind.exsy,
                        onTap: () => setState(() => _kind = CodeKind.exsy),
                      ),
                      const SizedBox(height: 10),
                      _Option(
                        title: "I'll make my own",
                        body:
                            'Something you can remember, like Chennai#Srm2026 or mango-river-blue-2026. '
                            'Numbers only, like 67913691839, are too easy to guess.',
                        selected: _kind == CodeKind.own,
                        onTap: () => setState(() => _kind = CodeKind.own),
                      ),
                      if (_kind == CodeKind.own) ...[
                        const SizedBox(height: 16),
                        _CodeField(
                          controller: _own,
                          hint: 'Your spare code',
                          obscure: !_show,
                          onToggle: () => setState(() => _show = !_show),
                          onChanged: (_) => setState(() => _error = null),
                        ),
                        const SizedBox(height: 8),
                        _StrengthMeter(
                          strength: SpareCode.strengthOf(_own.text),
                        ),
                        const SizedBox(height: 10),
                        _CodeRules(code: _own.text),
                        const SizedBox(height: 12),
                        _CodeField(
                          controller: _again,
                          hint: 'Type it again',
                          obscure: !_show,
                          onChanged: (_) => setState(() => _error = null),
                        ),
                      ],
                    ],
                  ),
                ),
        ),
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
        const SizedBox(height: 26),
        PrimaryButton(
          label: !exsy
              ? "Use Google's lock"
              : (widget.newCodeOnly
                    ? 'Make the new code'
                    : "Use exsy's own lock"),
          loading: _working,
          onPressed: _continue,
        ),
      ],
    );
  }
}

/// One choice as a card: lime border when picked.
class _Option extends StatelessWidget {
  const _Option({
    required this.title,
    required this.body,
    required this.selected,
    required this.onTap,
    this.tag,
  });

  final String title;
  final String body;
  final String? tag;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected
            ? AppColors.primary.withValues(alpha: 0.08)
            : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(
            color: selected ? AppColors.primary : AppColors.line,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 18,
                  height: 18,
                  margin: const EdgeInsets.only(top: 1),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected
                          ? AppColors.primary
                          : AppColors.mutedForeground,
                      width: 2,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: selected
                      ? Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                          ),
                        )
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (tag != null) ...[
                            const SizedBox(width: 8),
                            Text(
                              tag!,
                              style: AppText.monoBold(
                                8,
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        body,
                        style: TextStyle(
                          color: AppColors.quiet,
                          fontSize: 11.5,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CodeField extends StatelessWidget {
  const _CodeField({
    required this.controller,
    required this.hint,
    required this.obscure,
    required this.onChanged,
    this.onToggle,
  });

  final TextEditingController controller;
  final String hint;
  final bool obscure;
  final ValueChanged<String> onChanged;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      autocorrect: false,
      enableSuggestions: false,
      onChanged: onChanged,
      style: const TextStyle(fontSize: 14),
      decoration: InputDecoration(
        hintText: hint,
        suffixIcon: onToggle == null
            ? null
            : TextButton(
                onPressed: onToggle,
                child: Text(
                  obscure ? 'SHOW' : 'HIDE',
                  style: AppText.monoBold(9, color: AppColors.primary),
                ),
              ),
      ),
    );
  }
}

/// Four bars and a word: how hard the user's own code is to guess.
class _StrengthMeter extends StatelessWidget {
  const _StrengthMeter({required this.strength});

  final CodeStrength strength;

  @override
  Widget build(BuildContext context) {
    final (filled, word, color) = switch (strength) {
      CodeStrength.tooShort => (1, 'TOO SHORT', AppColors.alert),
      CodeStrength.weak => (2, 'EASY TO GUESS', AppColors.alert),
      CodeStrength.okay => (3, 'GOOD', AppColors.softLime),
      CodeStrength.strong => (4, 'STRONG', AppColors.primary),
    };
    return Row(
      children: [
        for (var i = 0; i < 4; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            child: Container(
              height: 4,
              decoration: BoxDecoration(
                color: i < filled ? color : AppColors.surfaceHigh,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ],
        const SizedBox(width: 10),
        Text(word, style: AppText.monoBold(8, color: color)),
      ],
    );
  }
}

/// What a code of the user's own needs, ticked off as it's typed.
class _CodeRules extends StatelessWidget {
  const _CodeRules({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    final c = code.trim();
    final words = c
        .split(RegExp(r'[\s\-_.,]+'))
        .where((w) => w.length >= 3)
        .length;
    final letters = RegExp('[A-Za-z]').hasMatch(c);
    final digits = RegExp(r'\d').hasMatch(c);
    final strength = SpareCode.strengthOf(c);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Rule(
          done: c.length >= 12,
          text: c.length >= 12
              ? '12 or more characters'
              : '12 or more characters - ${c.length} of 12 so far',
        ),
        _Rule(done: letters && digits, text: 'Letters and numbers'),
        _Rule(
          done: words >= 4,
          text: 'Or instead: four words, like mango-river-blue-2026',
          optional: true,
        ),
        if (strength == CodeStrength.weak)
          const _Rule(
            done: false,
            text: 'Too easy to guess - avoid repeats like aaaa, runs like 12345 or qwerty, and "password"',
          ),
      ],
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule({required this.done, required this.text, this.optional = false});

  final bool done;
  final String text;

  /// An alternative to the rules above it: not ticked isn't a problem.
  final bool optional;

  @override
  Widget build(BuildContext context) {
    final color = done
        ? AppColors.primary
        : (optional ? AppColors.mutedForeground : AppColors.quiet);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: done
                ? LucideIcon(Lucide.check, size: 13, color: AppColors.primary)
                : Container(
                    width: 13,
                    height: 13,
                    alignment: Alignment.center,
                    child: Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: color, fontSize: 11, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

/// The popup with the spare code: copy it, save it somewhere safe. It stays
/// until the user says they've saved it.
Future<void> showSpareCodeNote(
  BuildContext context, {
  required String code,
  required CodeKind kind,
  required bool keyTravels,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) =>
        _SpareCodeNote(code: code, kind: kind, keyTravels: keyTravels),
  );
}

class _SpareCodeNote extends StatelessWidget {
  const _SpareCodeNote({
    required this.code,
    required this.kind,
    required this.keyTravels,
  });

  final String code;
  final CodeKind kind;
  final bool keyTravels;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.sheet,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: AppColors.sheetEdge),
      ),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('SAVE YOUR SPARE CODE', style: AppText.label),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
              decoration: BoxDecoration(
                color: AppColors.input,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.limeDim),
              ),
              child: SelectableText(
                code,
                textAlign: TextAlign.center,
                style: kind == CodeKind.exsy
                    ? AppText.monoBold(15, color: AppColors.primary)
                    : TextStyle(
                        color: AppColors.primary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Copy it and keep it somewhere safe - your notes, a password manager, or on paper. '
              "You'll need it only on a new phone that wasn't restored from your Google backup. "
              "If it's lost then, nobody - not exsy, not Google - can open your backup."
              '${keyTravels ? '' : "\n\nThis phone has no screen lock, so after a reinstall exsy will ask for this code too. "
                        'Set a screen lock and it won\'t.'}',
              style: TextStyle(
                color: AppColors.quiet,
                fontSize: 12,
                height: 1.55,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: CompactButton(
                    label: 'COPY CODE',
                    icon: Lucide.notepadText,
                    filled: false,
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: code));
                      if (context.mounted)
                        showToast(context, 'Spare code copied');
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: CompactButton(
                    label: "I'VE SAVED IT",
                    onPressed: () => Navigator.of(context).pop(),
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
