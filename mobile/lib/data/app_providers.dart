import 'dart:typed_data';

import 'package:flutter/material.dart' show ThemeMode;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'account/google_account.dart';
import 'accounts/accounts_service.dart';
import 'backup/backup_service.dart';
import 'backup/drive_backup_store.dart';
import 'backup/key_safe.dart';
import 'capture/capture_inbox.dart';
import 'capture/capture_journal.dart';
import 'capture/capture_processor.dart';
import 'categories/category_repository.dart';
import 'local/app_database.dart';
import 'notifications/notification_bridge.dart';
import 'sms/sms_bridge.dart';
import 'sms/sms_capture.dart';
import 'transactions/transaction_repository.dart';
import 'upi/upi_bridge.dart';

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

/// The Google account exsy is signed in with.
final accountGatewayProvider = Provider<AccountGateway>(
  (ref) => GoogleAccountGateway(),
);

/// The backup file in the signed-in user's own Google Drive.
final backupStoreProvider = Provider<BackupStore>((ref) {
  final account = ref.watch(accountGatewayProvider);
  return DriveBackupStore(
    accessToken: ({bool refresh = false}) =>
        account.accessToken(refresh: refresh),
  );
});

/// Android's safe, where the phone keeps exsy's own lock's key.
final keySafeProvider = Provider<KeySafe>((ref) => BlockStoreKeySafe());

final backupServiceProvider = Provider<BackupService>((ref) {
  final service = BackupService(
    db: ref.watch(databaseProvider),
    store: ref.watch(backupStoreProvider),
    account: ref.watch(accountGatewayProvider),
    keys: ref.watch(keySafeProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

/// How the backup is locked; null until a new user picks (then the choice
/// screen shows).
final backupLockProvider = StreamProvider<BackupLockMode?>((ref) {
  return ref
      .watch(databaseProvider)
      .watchSetting(BackupService.lockKey)
      .map(
        (mode) => mode == null ? null : BackupLockMode.values.asNameMap()[mode],
      );
});

/// When the last backup was, whether one is running, what stopped it.
final backupStatusProvider = StreamProvider<BackupStatus>((ref) async* {
  final service = ref.watch(backupServiceProvider);
  yield service.status;
  yield* service.changes;
});

final transactionRepositoryProvider = Provider<TransactionRepository>((ref) {
  return TransactionRepository(db: ref.watch(databaseProvider));
});

final transactionsStreamProvider = StreamProvider<List<LocalTransaction>>((
  ref,
) {
  return ref.watch(transactionRepositoryProvider).watchAll();
});

final categoryRepositoryProvider = Provider<CategoryRepository>((ref) {
  return CategoryRepository(db: ref.watch(databaseProvider));
});

final categoriesStreamProvider = StreamProvider<List<LocalCategory>>((ref) {
  return ref.watch(categoryRepositoryProvider).watchAll();
});

final smsBridgeProvider = Provider<SmsBridge>((ref) => SmsBridge());

final captureJournalProvider = Provider<CaptureJournal>(
  (ref) => CaptureJournal(db: ref.watch(databaseProvider)),
);

final smsCaptureProvider = Provider<SmsCapture>((ref) {
  return SmsCapture(
    bridge: ref.watch(smsBridgeProvider),
    transactions: ref.watch(transactionRepositoryProvider),
    db: ref.watch(databaseProvider),
    journal: ref.watch(captureJournalProvider),
  );
});

final notificationBridgeProvider = Provider<NotificationBridge>(
  (ref) => NotificationBridge(),
);

final captureInboxProvider = Provider<CaptureInboxBridge>(
  (ref) => CaptureInboxBridge(),
);

final captureProcessorProvider = Provider<CaptureProcessor>((ref) {
  return CaptureProcessor(
    inbox: ref.watch(captureInboxProvider),
    sms: ref.watch(smsCaptureProvider),
    transactions: ref.watch(transactionRepositoryProvider),
    db: ref.watch(databaseProvider),
    journal: ref.watch(captureJournalProvider),
  );
});

/// Payments seen starting in a UPI app that nothing has confirmed yet.
final pendingPaymentsProvider = StreamProvider<List<PaymentAttempt>>((ref) {
  return ref.watch(databaseProvider).watchPendingAttempts();
});

/// Every message the capture pipeline has looked at, newest first.
final captureLogProvider = StreamProvider<List<CaptureLog>>(
  (ref) => ref.watch(databaseProvider).watchCaptureLog(),
);

final upiBridgeProvider = Provider<UpiBridge>((ref) => UpiBridge());

/// The UPI apps on this phone.
final installedUpiAppsProvider = FutureProvider<List<UpiApp>>(
  (ref) => ref.watch(upiBridgeProvider).installedApps(),
);

/// An app's icon (PNG bytes), shown on what exsy read from it; null when
/// the app isn't on this phone.
final appIconProvider = FutureProvider.family<Uint8List?, String>((
  ref,
  package,
) async {
  try {
    return await ref.watch(upiBridgeProvider).appIcon(package);
  } catch (_) {
    return null;
  }
});

final merchantAliasesProvider = StreamProvider<Map<String, String>>((ref) {
  return ref.watch(databaseProvider).watchMerchantAliases();
});

final accountsServiceProvider = Provider<AccountsService>((ref) {
  return AccountsService(
    db: ref.watch(databaseProvider),
    sms: ref.watch(smsCaptureProvider),
    bridge: ref.watch(smsBridgeProvider),
  );
});

final spacesProvider = StreamProvider<List<Space>>(
  (ref) => ref.watch(databaseProvider).watchSpaces(),
);

final bankAccountsProvider = StreamProvider<List<BankAccount>>((ref) {
  return ref.watch(databaseProvider).watchBankAccounts();
});

/// Which bank account each UPI app's received money is filed under.
final upiAppAccountsProvider = StreamProvider<Map<String, String>>((ref) {
  return ref.watch(databaseProvider).watchUpiAppAccounts();
});

final setupDoneProvider = StreamProvider<bool>((ref) {
  return ref
      .watch(databaseProvider)
      .watchSetting(setupDoneKey)
      .map((v) => v == '1');
});

final _currentSpaceIdProvider = StreamProvider<String?>((ref) {
  return ref.watch(databaseProvider).watchSetting(currentSpaceKey);
});

/// The space on screen - the one picked last, else the first.
final currentSpaceProvider = Provider<Space?>((ref) {
  final spaces = ref.watch(spacesProvider).value ?? const <Space>[];
  final id = ref.watch(_currentSpaceIdProvider).value;
  return spaces.where((s) => s.id == id).firstOrNull ?? spaces.firstOrNull;
});

/// The current space's transactions, newest first - what every screen
/// shows.
final spaceTransactionsProvider = Provider<AsyncValue<List<LocalTransaction>>>((
  ref,
) {
  final all = ref.watch(transactionsStreamProvider);
  final space = ref.watch(currentSpaceProvider);
  return all.whenData(
    (rows) => space == null
        ? rows
        : [
            for (final t in rows)
              if (t.spaceId == space.id) t,
          ],
  );
});

/// The account owner's name, as Google has it; null until known.
final accountNameProvider = StreamProvider<String?>(
  (ref) => ref.watch(databaseProvider).watchSetting('account_name'),
);

/// The chosen look: light unless the user picks dark or "follow the phone".
final themeModeProvider = StreamProvider<ThemeMode>((ref) {
  return ref
      .watch(databaseProvider)
      .watchSetting('theme_choice')
      .map(
        (v) => switch (v) {
          'dark' => ThemeMode.dark,
          'system' => ThemeMode.system,
          _ => ThemeMode.light,
        },
      );
});
