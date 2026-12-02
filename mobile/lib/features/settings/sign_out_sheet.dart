import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/sheet.dart';
import '../auth/auth_controller.dart';

/// Signing out, opened from Settings: says what happens to the phone's
/// records, then backs up and signs out - or says why it couldn't.
Future<void> showSignOutSheet(BuildContext context) {
  return showExsySheet<void>(context, builder: (_) => const _SignOutSheet());
}

class _SignOutSheet extends ConsumerStatefulWidget {
  const _SignOutSheet();

  @override
  ConsumerState<_SignOutSheet> createState() => _SignOutSheetState();
}

class _SignOutSheetState extends ConsumerState<_SignOutSheet> {
  bool _working = false;
  String? _problem;

  Future<void> _signOut() async {
    setState(() {
      _working = true;
      _problem = null;
    });
    final navigator = Navigator.of(context);
    String? problem;
    try {
      problem = await ref.read(authControllerProvider.notifier).signOut();
    } catch (e) {
      problem = "Couldn't sign out ($e).";
    }
    if (!mounted) return;
    if (problem == null) {
      navigator.pop();
    } else {
      setState(() {
        _working = false;
        _problem = '$problem\nNothing was removed from this phone.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = ref.watch(authControllerProvider).email ?? 'your account';
    return SheetScaffold(
      eyebrow: 'SIGN OUT',
      title: 'Sign out of exsy?',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Your payments are backed up to $email\'s Google Drive first, then taken off this phone. '
            'Sign in with the same account - here or on any phone - to get them all back.',
            style: TextStyle(color: AppColors.quiet, fontSize: 13, height: 1.6),
          ),
          if (_problem != null) ...[
            const SizedBox(height: 14),
            Text(
              _problem!,
              style: const TextStyle(
                color: AppColors.alert,
                fontSize: 11,
                height: 1.5,
              ),
            ),
          ],
          const SizedBox(height: 24),
          PrimaryButton(
            label: 'Back up and sign out',
            loading: _working,
            onPressed: _signOut,
          ),
        ],
      ),
    );
  }
}
