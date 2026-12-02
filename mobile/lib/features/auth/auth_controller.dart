import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/account/google_account.dart';
import '../../data/app_providers.dart';
import '../../data/backup/backup_lock.dart';
import '../../data/backup/backup_service.dart';
import '../../data/backup/drive_backup_store.dart';

enum AuthStatus {
  /// Starting up.
  unknown,
  signedOut,

  /// Google's sign-in is open, or the account's backup is being brought back.
  signingIn,
  signedIn,
}

class AuthState {
  const AuthState({
    required this.status,
    this.email,
    this.errorMessage,
    this.restored,
    this.needsCode,
  });

  final AuthStatus status;

  /// The Google account the phone's records belong to.
  final String? email;
  final String? errorMessage;

  /// What signing in found - set right after a sign-in, for the welcome note.
  final RestoreResult? restored;

  /// The account's backup is under exsy's own lock and this phone has no
  /// key: its spare code is asked for (who made it, for the hint).
  final CodeKind? needsCode;

  static const initial = AuthState(status: AuthStatus.unknown);
}

/// exsy's sign-in: Google only. The phone's records belong to the signed-in
/// Google account and are backed up to its Drive; signing in on a new phone
/// brings them back, and signing out takes them off the phone once they're
/// safely backed up.
///
/// Signed-in is remembered on the phone, so exsy opens and keeps capturing
/// offline; Google is only asked for a token when a backup goes up.
/// The signed-in account owner's name, as Google has it ("A Mohammed
/// Shajith") - kept on this phone only, for the greeting.
const accountNameKey = 'account_name';

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    unawaited(_start());
    return AuthState.initial;
  }

  Future<void> _start() async {
    final db = ref.read(databaseProvider);
    await db.ensureDefaultCategories();
    final email = await db.setting(BackupService.accountKey);
    if (email == null) {
      state = const AuthState(status: AuthStatus.signedOut);
      return;
    }
    state = AuthState(status: AuthStatus.signedIn, email: email);
    final backup = ref.read(backupServiceProvider);
    await backup.load();
    backup.watch();
    // Drive tokens are asked for this account when a backup goes up - quietly,
    // without Google's sign-in (no "Signing you in" each time exsy opens).
    ref.read(accountGatewayProvider).useAccount(email);
    if (await db.setting(accountNameKey) == null) unawaited(_fetchName());
  }

  /// Signed in before exsy kept the name (before 3.0): ask Drive once.
  Future<void> _fetchName() async {
    final store = ref.read(backupStoreProvider);
    if (store is! DriveBackupStore) return;
    try {
      final name = await store.displayName();
      if (name != null)
        await ref.read(databaseProvider).setSetting(accountNameKey, name);
    } catch (e) {
      debugPrint('No name from Drive: $e');
    }
  }

  Future<void> signIn() async {
    state = const AuthState(status: AuthStatus.signingIn);
    final account = ref.read(accountGatewayProvider);
    try {
      final user = await account.signIn();
      final name = user.name?.trim();
      if (name != null && name.isNotEmpty)
        await ref.read(databaseProvider).setSetting(accountNameKey, name);
      final backup = ref.read(backupServiceProvider);
      final result = await backup.restoreOrStart(user.email);
      backup.watch();
      state = AuthState(
        status: AuthStatus.signedIn,
        email: user.email,
        restored: result,
      );
    } on SignInCancelled {
      state = const AuthState(status: AuthStatus.signedOut);
    } on SpareCodeNeeded catch (e) {
      state = AuthState(status: AuthStatus.signingIn, needsCode: e.kind);
    } catch (e, stack) {
      debugPrint('Sign-in failed: $e\n$stack');
      unawaited(account.signOut().catchError((Object _) {}));
      state = AuthState(
        status: AuthStatus.signedOut,
        errorMessage: _friendly(e),
      );
    }
  }

  /// Opens the account's locked backup with its spare code. Returns why it
  /// couldn't; null once signed in.
  Future<String?> unlock(String code) async {
    final kind = state.needsCode;
    final backup = ref.read(backupServiceProvider);
    try {
      final result = await backup.unlockWithCode(code);
      backup.watch();
      state = AuthState(
        status: AuthStatus.signedIn,
        email: await ref
            .read(databaseProvider)
            .setting(BackupService.accountKey),
        restored: result,
      );
      return null;
    } on WrongSpareCode {
      state = AuthState(status: AuthStatus.signingIn, needsCode: kind);
      return "That code doesn't open this backup. Check it and try again.";
    }
  }

  /// No spare code: start this phone fresh, under the same account. The
  /// locked backup is replaced at the first backup.
  Future<void> startOverWithoutCode() async {
    final backup = ref.read(backupServiceProvider);
    final result = await backup.startOverWithoutCode();
    backup.watch();
    state = AuthState(
      status: AuthStatus.signedIn,
      email: await ref.read(databaseProvider).setting(BackupService.accountKey),
      restored: result,
    );
  }

  /// Backs out of the spare-code step: signed out, nothing changed.
  Future<void> cancelUnlock() async {
    await ref.read(accountGatewayProvider).signOut().catchError((Object _) {});
    state = const AuthState(status: AuthStatus.signedOut);
  }

  /// Backs up, then takes this account's records off the phone and signs
  /// out. Returns why it couldn't, leaving everything as it was; null once
  /// signed out.
  Future<String?> signOut() async {
    final backup = ref.read(backupServiceProvider);
    var backedUp = await backup.backUpNow();
    // Drive wants the user's OK again: ask now, on screen, then back up.
    if (!backedUp && backup.status.needsAccess) {
      try {
        backedUp = await backup.reconnect();
      } catch (e, stack) {
        debugPrint('Asking for Drive access failed: $e\n$stack');
        return "Google couldn't open its permission window ($e). Try again, or use Back up now in Settings.";
      }
    }
    if (!backedUp) {
      return backup.status.needsAccess
          ? 'Allow exsy to use your Google Drive so your payments can be backed up first.'
          : (backup.status.problem ?? "Couldn't back up - nothing was removed.");
    }
    backup.stop();
    final db = ref.read(databaseProvider);
    await db.clearAccountRecords();
    await ref.read(accountGatewayProvider).signOut().catchError((Object _) {});
    state = const AuthState(status: AuthStatus.signedOut);
    return null;
  }

  static String _friendly(Object e) {
    final text = '$e';
    if (text.contains('SocketException') || text.contains('ClientException')) {
      return "Couldn't reach Google - check your connection and try again.";
    }
    if (text.contains('clientConfigurationError') ||
        text.contains('DEVELOPER_ERROR')) {
      return "Google didn't accept exsy's sign-in setup. ($text)";
    }
    return "Couldn't sign in: $text";
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);
